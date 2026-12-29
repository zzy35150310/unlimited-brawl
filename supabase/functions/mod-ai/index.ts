// Supabase Edge Function: mod-ai
// 作用：客户端只发「一句话点子」，服务器验证账号、扣每日额度，再用服务器上的
//       OPENROUTER_API_KEY 调模型。OpenRouter 密钥永远不会出现在游戏客户端里。
//
// 部署：Supabase Dashboard → Edge Functions → 新建 mod-ai → 粘贴本文件 → Deploy
// 必需 Secret：OPENROUTER_API_KEY
// 可选 Secret：MOD_DAILY_LIMIT（默认 5，每个账号每天次数）
//              OPENROUTER_MODEL（默认 nvidia/nemotron-3-super-120b-a12b:free）
//
// 数据库：先执行 tools/create_mod_ai_tables.sql

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-brawl-user, x-brawl-token, x-title",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const SUPABASE_URL = (Deno.env.get("SUPABASE_URL") ?? "").replace(/\/$/, "");
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const OPENROUTER_KEY = Deno.env.get("OPENROUTER_API_KEY") ?? "";
const MODEL = Deno.env.get("OPENROUTER_MODEL") ??
  "nvidia/nemotron-3-super-120b-a12b:free";
const DAILY_LIMIT = Math.max(1, Number(Deno.env.get("MOD_DAILY_LIMIT") ?? "5") || 5);
const TZ_OFFSET_MS = 8 * 60 * 60 * 1000; // 北京时间

const SYSTEM_PROMPT = `你是《无限制全员格斗》的模组设计师。根据玩家的一句话点子，设计一个搞笑、有梗、能直接用于战斗的中文模组。
只输出 JSON，不要 Markdown，不要解释。
格式：{"name":"模组名（≤12字）","desc":"一句话介绍（≤50字）","effects":{"hp_mul":1.0,"atk_mul":1.0,"walk_mul":1.0,"energy_regen":0,"jump_mul":1.0}}
规则：
1. 五个数值必须全部填写，没变化填 1.0（energy_regen 填 0）。
2. 范围：hp_mul 0.5~2.0，atk_mul 0.5~2.0，walk_mul 0.7~1.5，energy_regen -5~10，jump_mul 0.8~1.25。
3. 正面与负面效果要大致平衡，不能全是增益；梗要贴近中文互联网，但不要低俗、歧视或色情。
4. 名字和介绍要短、有画面感，比如「冰红茶上头」「贴脸开大」。`;

const MOD_SCHEMA = {
  name: "brawl_mod",
  strict: true,
  schema: {
    type: "object",
    properties: {
      name: { type: "string" },
      desc: { type: "string" },
      effects: {
        type: "object",
        properties: {
          hp_mul: { type: "number" },
          atk_mul: { type: "number" },
          walk_mul: { type: "number" },
          energy_regen: { type: "number" },
          jump_mul: { type: "number" },
        },
        required: ["hp_mul", "atk_mul", "walk_mul", "energy_regen", "jump_mul"],
        additionalProperties: false,
      },
    },
    required: ["name", "desc", "effects"],
    additionalProperties: false,
  },
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json; charset=utf-8" },
  });
}

function fail(message: string, status: number): Response {
  return json({ error: { message } }, status);
}

function sbHeaders(): Record<string, string> {
  return {
    apikey: SERVICE_KEY,
    Authorization: `Bearer ${SERVICE_KEY}`,
    "Content-Type": "application/json",
  };
}

function todayCN(): string {
  return new Date(Date.now() + TZ_OFFSET_MS).toISOString().slice(0, 10);
}

async function verifyAccount(username: string, hash: string): Promise<boolean> {
  if (!username || !/^[a-f0-9]{64}$/.test(hash)) return false;
  const url = `${SUPABASE_URL}/rest/v1/game_accounts` +
    `?username=eq.${encodeURIComponent(username)}` +
    `&password_hash=eq.${encodeURIComponent(hash)}&select=id&limit=1`;
  const r = await fetch(url, { headers: sbHeaders() });
  if (!r.ok) return false;
  const rows = await r.json();
  return Array.isArray(rows) && rows.length > 0;
}

async function usedToday(username: string, day: string): Promise<number> {
  const url = `${SUPABASE_URL}/rest/v1/mod_ai_usage` +
    `?username=eq.${encodeURIComponent(username)}&day=eq.${day}&select=count`;
  const r = await fetch(url, { headers: sbHeaders() });
  if (!r.ok) return 0;
  const rows = await r.json();
  return Array.isArray(rows) && rows.length > 0 ? Number(rows[0].count) || 0 : 0;
}

async function takeQuota(username: string, day: string): Promise<number> {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/mod_ai_take_quota`, {
    method: "POST",
    headers: sbHeaders(),
    body: JSON.stringify({ p_username: username, p_day: day, p_limit: DAILY_LIMIT }),
  });
  if (!r.ok) throw new Error(`quota rpc ${r.status}`);
  return Number(await r.json());
}

async function refundQuota(username: string, day: string): Promise<void> {
  await fetch(`${SUPABASE_URL}/rest/v1/rpc/mod_ai_refund_quota`, {
    method: "POST",
    headers: sbHeaders(),
    body: JSON.stringify({ p_username: username, p_day: day }),
  }).catch(() => {});
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  if (req.method !== "POST") return fail("只支持 POST", 405);
  if (!SUPABASE_URL || !SERVICE_KEY) return fail("服务器缺少 Supabase 配置", 500);

  let username = "";
  try {
    username = decodeURIComponent(req.headers.get("x-brawl-user") ?? "").trim();
  } catch {
    return fail("账号格式错误，请重新登录", 401);
  }
  const hash = (req.headers.get("x-brawl-token") ?? "").trim().toLowerCase();
  if (!username || !hash) return fail("缺少登录信息，请重新登录", 401);

  const day = todayCN();
  let charged = false;
  let refunded = false;
  const refundOnce = async (): Promise<void> => {
    if (!charged || refunded) return;
    refunded = true;
    await refundQuota(username, day);
  };
  try {
    if (!(await verifyAccount(username, hash))) {
      return fail("账号或密码已失效，请重新登录", 401);
    }

    let body: Record<string, unknown> = {};
    try {
      const parsed = await req.json();
      if (parsed && typeof parsed === "object") body = parsed as Record<string, unknown>;
    } catch {
      return fail("请求格式错误", 400);
    }

    // 查额度
    if (body.ping === true) {
      const used = await usedToday(username, day);
      return json({
        ok: true,
        limit: DAILY_LIMIT,
        used,
        remaining: Math.max(0, DAILY_LIMIT - used),
        day,
      });
    }

    if (!OPENROUTER_KEY) {
      return fail("服务器还没配置 OPENROUTER_API_KEY", 500);
    }
    const prompt = String(body.prompt ?? "").trim().slice(0, 200);
    if (!prompt) return fail("先写点想法", 400);

    // 先扣额度，防止并发请求绕过限制
    const used = await takeQuota(username, day);
    if (used < 0) {
      return fail("今天的 AI 额度用完了，明天再来", 429);
    }
    charged = true;

    // 只把固定提示词和玩家点子发给模型；模型、Schema 都由服务器决定
    const payload = {
      model: MODEL,
      messages: [
        { role: "system", content: SYSTEM_PROMPT },
        { role: "user", content: prompt },
      ],
      response_format: { type: "json_schema", json_schema: MOD_SCHEMA },
      temperature: 0.9,
      max_tokens: 1500,
      reasoning: { effort: "low" },
    };

    const started = Date.now();
    const r = await fetch("https://openrouter.ai/api/v1/chat/completions", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${OPENROUTER_KEY}`,
        "X-Title": "UnlimitedBrawl",
      },
      body: JSON.stringify(payload),
    });
    const text = await r.text();

    if (!r.ok) {
      await refundOnce();
      let detail = "";
      try {
        const e = JSON.parse(text);
        detail = String(e?.error?.message ?? "").slice(0, 80);
      } catch {
        // 忽略
      }
      console.error("openrouter", r.status, text.slice(0, 300));
      return fail(detail ? `模型调用失败：${detail}` : `模型调用失败（${r.status}）`, 502);
    }

    // 内容为空也退回额度，避免玩家白扣一次
    let content = "";
    try {
      const parsed = JSON.parse(text);
      content = String(parsed?.choices?.[0]?.message?.content ?? "");
    } catch {
      // 交给客户端报错
    }
    if (!content.trim()) {
      await refundOnce();
      return fail("AI 没返回内容，请再试一次（本次不扣额度）", 502);
    }

    console.log("mod-ai ok", username, "used", used, "ms", Date.now() - started);
    return new Response(text, {
      status: 200,
      headers: { ...CORS_HEADERS, "Content-Type": "application/json; charset=utf-8" },
    });
  } catch (e) {
    console.error("mod-ai error", e);
    await refundOnce();
    return fail("服务器开小差了，稍后再试", 500);
  }
});
