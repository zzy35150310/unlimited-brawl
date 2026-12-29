// Supabase Edge Function: email-code
// 作用：给《无限制全员格斗》的账号绑定邮箱，发 6 位验证码并校验。
//      QQ 邮箱的 SMTP 授权码只存在服务器 Secret 里，永远不会出现在游戏客户端。
//
// 部署：Supabase Dashboard → Edge Functions → 新建 email-code → 粘贴本文件 → Deploy
//
// ⚠ 部署时把「Enforce JWT Verification」**关掉**（和已有的 mod-ai 保持一致）：
//   本项目不用 Supabase Auth，账号鉴权靠 X-Brawl-User / X-Brawl-Token 两个自定义头，
//   而且客户端用的是 sb_publishable_ 开头的键（不是 JWT），开着 JWT 校验会被网关直接 401。
//
// 必需 Secret：
//   QQ_SMTP_USER    你的 QQ 邮箱地址，例如 123456@qq.com
//   QQ_SMTP_CODE    QQ 邮箱设置里生成的「SMTP 授权码」（不是登录密码）
//   EMAIL_CODE_SALT 一串随机字符，给验证码加盐哈希用（随便敲 32 位，别外传）
// 可选 Secret：
//   SMTP_HOST（默认 smtp.qq.com）
//   SMTP_PORT（默认 465）
//   EMAIL_DAILY_LIMIT（每账号每天发码上限，默认 10）
//   EMAIL_SEND_GAP_SEC（两次发码最小间隔秒数，默认 60）
//
// 数据库：先执行 tools/create_email_bind_tables.sql
//
// ⚠ 为什么走 465：Supabase Edge Functions 明确封禁出站 25 和 587 端口
//   （见 https://supabase.com/docs/guides/functions/limits），
//   465 是 SMTP over TLS，不在封禁名单里。
//
// 部署后先自测 SMTP 通道通不通（不发信，只登录）：
//   curl -X POST 'https://<项目>.supabase.co/functions/v1/email-code' \
//     -H 'Content-Type: application/json' \
//     -H 'X-Brawl-User: <你的账号名>' -H 'X-Brawl-Token: <密码的sha256>' \
//     -d '{"action":"smtp_test"}'

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-brawl-user, x-brawl-token, x-title",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const SUPABASE_URL = (Deno.env.get("SUPABASE_URL") ?? "").replace(/\/$/, "");
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const SMTP_HOST = Deno.env.get("SMTP_HOST") ?? "smtp.qq.com";
const SMTP_PORT = Number(Deno.env.get("SMTP_PORT") ?? "465") || 465;
const SMTP_USER = (Deno.env.get("QQ_SMTP_USER") ?? "").trim();
const SMTP_CODE = (Deno.env.get("QQ_SMTP_CODE") ?? "").trim();
const CODE_SALT = Deno.env.get("EMAIL_CODE_SALT") ?? "";

const DAILY_LIMIT = Math.max(1, Number(Deno.env.get("EMAIL_DAILY_LIMIT") ?? "10") || 10);
const SEND_GAP_SEC = Math.max(10, Number(Deno.env.get("EMAIL_SEND_GAP_SEC") ?? "60") || 60);
const CODE_TTL_SEC = 600;   // 验证码 10 分钟有效
const MAX_TRIES = 5;        // 同一验证码最多试 5 次

// ---------------- 基础工具 ----------------

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

function fail(message: string, status: number): Response {
  return json({ error: message, message }, status);
}

function sbHeaders(): Record<string, string> {
  return {
    apikey: SERVICE_KEY,
    Authorization: `Bearer ${SERVICE_KEY}`,
    "Content-Type": "application/json",
  };
}

function isValidEmail(s: string): boolean {
  return s.length <= 254 && /^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$/.test(s);
}

function maskEmail(s: string): string {
  const at = s.indexOf("@");
  if (at <= 0) return s;
  const name = s.slice(0, at);
  const head = name.slice(0, Math.min(2, name.length));
  return `${head}***${s.slice(at)}`;
}

/**
 * 6 位数字验证码，用 CSPRNG。
 * 不用 Math.random()：它不是密码学安全的，V8 的 xorshift128+ 状态可以从少量输出
 * 反推，验证码就变得可预测了（6 位只有 90 万种可能，本来就很怕被猜）。
 */
function randomCode6(): string {
  const buf = new Uint32Array(1);
  // 拒绝采样，避免取模偏差（0xFFFFFFFF 不是 900000 的整数倍）
  const LIMIT = Math.floor(0xFFFFFFFF / 900000) * 900000;
  let v = 0;
  do {
    crypto.getRandomValues(buf);
    v = buf[0];
  } while (v >= LIMIT);
  return String(100000 + (v % 900000));
}

/** 调 PostgREST 的 RPC（原子操作都放在数据库里，见 create_email_bind_tables.sql） */
async function rpc(fn: string, params: Record<string, unknown>): Promise<any | null> {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: sbHeaders(),
    body: JSON.stringify(params),
  });
  if (!r.ok) return null;
  try {
    return await r.json();
  } catch (_) {
    return null;
  }
}

async function sha256Hex(s: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function b64encode(s: string): string {
  const bytes = new TextEncoder().encode(s);
  let bin = "";
  const CHUNK = 0x8000;
  for (let i = 0; i < bytes.length; i += CHUNK) {
    bin += String.fromCharCode(...bytes.subarray(i, i + CHUNK));
  }
  return btoa(bin);
}

/** 用账号名 + 密码哈希验证账号，成功返回 {id} */
async function verifyAccount(username: string, hash: string): Promise<{ id: string } | null> {
  const url = `${SUPABASE_URL}/rest/v1/game_accounts?username=eq.${encodeURIComponent(username)}` +
    `&password_hash=eq.${encodeURIComponent(hash)}&select=id&limit=1`;
  const r = await fetch(url, { headers: sbHeaders() });
  if (!r.ok) return null;
  const arr = await r.json();
  return Array.isArray(arr) && arr.length > 0 ? arr[0] : null;
}

// ---------------- 极简 SMTP over TLS ----------------

type SmtpConn = {
  conn: any;
  reader: ReadableStreamDefaultReader<Uint8Array>;
  dec: TextDecoder;
  buf: string;
};

async function smtpConnect(): Promise<SmtpConn> {
  const conn = await Deno.connectTls({ hostname: SMTP_HOST, port: SMTP_PORT });
  return { conn, reader: conn.readable.getReader(), dec: new TextDecoder(), buf: "" };
}

/** 读到一行（\r\n 结尾） */
async function smtpLine(c: SmtpConn): Promise<string> {
  const deadline = Date.now() + 20000;
  for (;;) {
    const idx = c.buf.indexOf("\r\n");
    if (idx >= 0) {
      const line = c.buf.slice(0, idx);
      c.buf = c.buf.slice(idx + 2);
      return line;
    }
    if (Date.now() > deadline) throw new Error("SMTP 超时（等响应行）");
    const { value, done } = await c.reader.read();
    if (done) throw new Error("SMTP 连接被对端关闭");
    c.buf += c.dec.decode(value, { stream: true });
  }
}

/** 读一条完整回复（"250-..." 多行，最后一行是 "250 ..."） */
async function smtpReply(c: SmtpConn): Promise<{ code: number; text: string }> {
  const lines: string[] = [];
  let code = 0;
  for (let i = 0; i < 50; i++) {
    const line = await smtpLine(c);
    lines.push(line);
    const m = /^(\d{3})([ -])/.exec(line);
    if (!m) continue;
    code = Number(m[1]);
    if (m[2] === " ") break;
  }
  return { code, text: lines.join(" | ") };
}

async function smtpWrite(c: SmtpConn, s: string): Promise<void> {
  await c.conn.write(new TextEncoder().encode(s));
}

async function smtpCmd(c: SmtpConn, cmd: string, expect: number[]): Promise<string> {
  // 命令里可能含中文（不会），但邮箱/口令都是 ASCII，直接发
  await smtpWrite(c, cmd + "\r\n");
  const r = await smtpReply(c);
  if (!expect.includes(r.code)) {
    throw new Error(`SMTP 命令失败 [${cmd.split(" ")[0]}] -> ${r.code} ${r.text}`);
  }
  return r.text;
}

/** 只登录、不发送。用于部署后自测 465 通道是否可用 */
async function smtpTestOnly(): Promise<void> {
  const c = await smtpConnect();
  try {
    const greet = await smtpReply(c);
    if (greet.code !== 220) throw new Error("SMTP 问候异常：" + greet.text);
    await smtpCmd(c, "EHLO brawl", [250]);
    await smtpCmd(c, "AUTH LOGIN", [334]);
    await smtpCmd(c, b64encode(SMTP_USER), [334]);
    await smtpCmd(c, b64encode(SMTP_CODE), [235]);
    await smtpCmd(c, "QUIT", [221]);
  } finally {
    try { c.conn.close(); } catch (_) { /* ignore */ }
  }
}

function buildMessage(to: string, subject: string, body: string): string {
  const host = SMTP_USER.split("@")[1] || "qq.com";
  const headers = [
    `From: =?UTF-8?B?${b64encode("无限制全员格斗")}?= <${SMTP_USER}>`,
    `To: <${to}>`,
    `Subject: =?UTF-8?B?${b64encode(subject)}?=`,
    `Date: ${new Date().toUTCString()}`,
    `Message-ID: <${crypto.randomUUID()}@${host}>`,
    "MIME-Version: 1.0",
    'Content-Type: text/plain; charset="UTF-8"',
    "Content-Transfer-Encoding: base64",
    "",
  ];
  // 正文 base64 折成 76 列（base64 字符集不含 "."，不会提前触发 DATA 结束）
  const b64 = b64encode(body).replace(/(.{76})/g, "$1\r\n");
  return headers.join("\r\n") + "\r\n" + b64 + "\r\n";
}

async function sendMail(to: string, subject: string, body: string): Promise<void> {
  if (!SMTP_USER || !SMTP_CODE) throw new Error("服务器未配置 QQ_SMTP_USER / QQ_SMTP_CODE");
  const c = await smtpConnect();
  try {
    const greet = await smtpReply(c);
    if (greet.code !== 220) throw new Error("SMTP 问候异常：" + greet.text);
    await smtpCmd(c, "EHLO brawl", [250]);
    await smtpCmd(c, "AUTH LOGIN", [334]);
    await smtpCmd(c, b64encode(SMTP_USER), [334]);
    await smtpCmd(c, b64encode(SMTP_CODE), [235]);
    await smtpCmd(c, `MAIL FROM:<${SMTP_USER}>`, [250]);
    await smtpCmd(c, `RCPT TO:<${to}>`, [250, 251]);
    await smtpCmd(c, "DATA", [354]);
    await smtpWrite(c, buildMessage(to, subject, body) + ".\r\n");
    const done = await smtpReply(c);
    if (done.code !== 250) throw new Error("SMTP 投递失败：" + done.text);
    await smtpCmd(c, "QUIT", [221]);
  } finally {
    try { c.conn.close(); } catch (_) { /* ignore */ }
  }
}

// ---------------- 各动作 ----------------

async function doStatus(accountId: string): Promise<Response> {
  const url = `${SUPABASE_URL}/rest/v1/account_emails?account_id=eq.${accountId}` +
    `&select=email,verified&limit=1`;
  const r = await fetch(url, { headers: sbHeaders() });
  const rows: any[] = r.ok ? await r.json() : [];
  if (!Array.isArray(rows) || rows.length === 0) return json({ ok: true, bound: false });
  return json({ ok: true, bound: true, email: rows[0].email, verified: !!rows[0].verified });
}

async function doSend(accountId: string, emailRaw: string): Promise<Response> {
  const email = emailRaw.trim().toLowerCase();
  if (!isValidEmail(email)) return fail("邮箱格式不对，检查一下", 400);
  if (!CODE_SALT) return fail("服务器缺少 EMAIL_CODE_SALT", 500);
  if (!SMTP_USER || !SMTP_CODE) return fail("服务器未配置发信账号", 500);

  const code = randomCode6();
  const codeHash = await sha256Hex(`${CODE_SALT}|${accountId}|${email}|${code}`);

  // 「查限流 → 写审计日志 → 写验证码」三步合成一个原子 RPC，不要拆成几次 HTTP：
  // 先 SELECT 计数再 INSERT 是两步，并发请求会同时读到 count < 上限而全部放行，
  // 「每天 10 次」就被并发绕过了（TOCTOU）。
  // 审计日志仍然只增不删：发信失败也占额度，否则可以故意发到会被 SMTP 拒收的
  // 地址来「退款额度」，同样能绕过限流。
  const claim = await rpc("email_start_send", {
    p_account_id: accountId,
    p_email: email,
    p_code_hash: codeHash,
    p_code_ttl: CODE_TTL_SEC,
    p_daily_limit: DAILY_LIMIT,
    p_gap_sec: SEND_GAP_SEC,
  });
  if (claim === null) return fail("服务器忙，稍后再试", 500);
  if (claim.ok !== true) {
    if (claim.reason === "daily_limit") {
      return fail(`今天验证码发得太多了，明天再试（每天上限 ${DAILY_LIMIT} 次）`, 429);
    }
    if (claim.reason === "gap") {
      const wait = Number(claim.wait);
      return fail(`刚发过，${wait > 0 ? wait : SEND_GAP_SEC} 秒后再点`, 429);
    }
    return fail("服务器忙，稍后再试", 500);
  }
  const logId = claim.log_id;

  const body =
    `你的验证码是：${code}\n\n` +
    `用于《无限制全员格斗》绑定邮箱，${Math.round(CODE_TTL_SEC / 60)} 分钟内有效。\n` +
    `如果这不是你本人的操作，忽略这封邮件即可。`;
  let sentOk = true;
  let sendErr = "";
  try {
    await sendMail(email, "【无限制全员格斗】邮箱验证码", body);
  } catch (e) {
    sentOk = false;
    sendErr = String(e).slice(0, 140);
  }

  // 记下结果（纯排查用，不参与限流；失败也不影响结果上报）
  await fetch(`${SUPABASE_URL}/rest/v1/email_send_log?id=eq.${logId}`, {
    method: "PATCH",
    headers: { ...sbHeaders(), Prefer: "return=minimal" },
    body: JSON.stringify({ sent_ok: sentOk }),
  }).catch(() => {});

  if (!sentOk) {
    // 发信失败：删掉刚写的验证码（它没用），但**保留**记账行，额度照扣
    await fetch(
      `${SUPABASE_URL}/rest/v1/email_codes?account_id=eq.${accountId}&code_hash=eq.${codeHash}`,
      { method: "DELETE", headers: sbHeaders() },
    ).catch(() => {});
    return fail("发信失败：" + sendErr, 502);
  }

  return json({
    ok: true,
    message: `验证码已发到 ${maskEmail(email)}，${Math.round(CODE_TTL_SEC / 60)} 分钟内有效`,
    ttl: CODE_TTL_SEC,
  });
}

async function doVerify(accountId: string, emailRaw: string, codeRaw: string): Promise<Response> {
  const email = emailRaw.trim().toLowerCase();
  const code = codeRaw.replace(/\D/g, "").slice(0, 6);
  if (!isValidEmail(email)) return fail("邮箱格式不对，检查一下", 400);
  if (!/^\d{6}$/.test(code)) return fail("请输入 6 位数字验证码", 400);

  // 比对 + 原子递增试错次数 + 清理过期码，全在数据库的一个事务里完成。
  // 拆成「读出 tries 再写回 tries+1」是读-改-写，并发猜错只会记 1 次，
  // 「同一码最多试 5 次」会被削弱。
  // 顺带一个 UX 好处：会比对所有仍在有效期内的码，玩家连点两次「发送验证码」
  // 后用先收到的那封也能绑上（旧写法只比对最新一条，会误报「验证码不对」）。
  const want = await sha256Hex(`${CODE_SALT}|${accountId}|${email}|${code}`);
  const res = await rpc("email_consume_code", {
    p_account_id: accountId,
    p_email: email,
    p_code_hash: want,
    p_max_tries: MAX_TRIES,
  });
  if (res === null) return fail("服务器忙，稍后再试", 500);
  if (res.ok !== true) {
    switch (String(res.reason)) {
      case "none":
        return fail("还没给这个邮箱发过验证码，先点「发送验证码」", 400);
      case "expired":
        return fail("验证码过期了，重新发一次", 400);
      case "tries":
        return fail("试错次数太多，重新发一次验证码", 429);
      default:
        return fail("验证码不对", 400);
    }
  }

  const up = await fetch(`${SUPABASE_URL}/rest/v1/account_emails`, {
    method: "POST",
    headers: { ...sbHeaders(), Prefer: "resolution=merge-duplicates,return=minimal" },
    body: JSON.stringify({
      account_id: accountId, email, verified: true,
      updated_at: new Date().toISOString(),
    }),
  });
  if (!up.ok) {
    // account_emails 上有 lower(email) 唯一索引：重复绑定别的账号已占用的邮箱时，
    // PostgREST 会返回 409 / PostgreSQL 错误码 23505
    const detail = await up.text().catch(() => "");
    if (up.status === 409 || detail.includes("23505")) {
      return fail("这个邮箱已经绑定到别的账号了，换一个，或先用它找回原账号", 409);
    }
    return fail("绑定失败，稍后再试", 500);
  }

  // 验证码已在 email_consume_code 里被删掉了（用过的码立即作废，防重放），这里不用再删。

  return json({ ok: true, email, message: `绑定成功：${maskEmail(email)}` });
}

// ---------------- 入口 ----------------

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS_HEADERS });
  if (!SUPABASE_URL || !SERVICE_KEY) return fail("服务器缺少 Supabase 配置", 500);

  // 请求头可能带非法百分号编码（例如 '%zz'），decodeURIComponent 会抛 URIError。
  // 这一行在 try/catch 之外，不自己兜住就会漏出无 JSON 结构的裸 500。
  let username = "";
  try {
    username = decodeURIComponent(req.headers.get("x-brawl-user") ?? "").trim();
  } catch (_) {
    return fail("账号凭据无效，请重新登录", 401);
  }
  const hash = (req.headers.get("x-brawl-token") ?? "").trim().toLowerCase();
  if (!username || !hash) return fail("缺少账号凭据，请重新登录", 401);

  let payload: any = {};
  try {
    payload = await req.json();
  } catch (_) {
    return fail("请求格式错误", 400);
  }
  const action = String(payload.action ?? "");

  // 所有动作（含 smtp_test）都要求有效账号登录，避免未认证的人拿这个函数
  // 反复触发 SMTP 连接、把发信账号拖进风控。
  const acc = await verifyAccount(username, hash);
  if (!acc) return fail("账号凭据无效，请重新登录", 401);

  try {
    switch (action) {
      case "status":
        return await doStatus(acc.id);
      case "send":
        return await doSend(acc.id, String(payload.email ?? ""));
      case "verify":
        return await doVerify(acc.id, String(payload.email ?? ""), String(payload.code ?? ""));
      case "smtp_test": {
        if (!SMTP_USER || !SMTP_CODE) return fail("服务器未配置 QQ_SMTP_USER / QQ_SMTP_CODE", 500);
        await smtpTestOnly();
        return json({
          ok: true,
          message: `SMTP 通道可用：${SMTP_HOST}:${SMTP_PORT}，账号 ${maskEmail(SMTP_USER)}`,
        });
      }
      default:
        return fail("未知操作", 400);
    }
  } catch (e) {
    return fail("服务器异常：" + String(e).slice(0, 160), 500);
  }
});
