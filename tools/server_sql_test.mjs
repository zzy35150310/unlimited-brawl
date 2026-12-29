// 服务端 SQL 行为测试 —— 用真正的 Postgres（PGlite = WASM 版 PG16）执行
// tools/create_email_bind_tables.sql，逐条验证限流与验证码状态机。
//
// 为什么需要它：Edge Function 和 SQL 在本地都跑不起来（没 Deno、没 Supabase），
// 光靠肉眼看 plpgsql 很容易漏（我第一版就写了个永远返回不到的 'expired' 死分支）。
//
// 运行：
//   mkdir -p /tmp/sqlcheck && cd /tmp/sqlcheck
//   npm i @electric-sql/pglite
//   node ~/Documents/trae_projects/1/unlimited-brawl/tools/server_sql_test.mjs
//   （脚本内 SQL_PATH 可用环境变量覆盖，默认指向上面的 .sql）
//
// 注意：PGlite 是单连接，构造不出真并发，所以「并发串行化」那条只验证了
// 「判定与记账在同一次调用内落库、不存在两步窗口」，证据强度有限（脚本里有标注）。

const SQL_PATH = process.env.SQL_PATH ||
  "/Users/zzy/Documents/trae_projects/1/unlimited-brawl/tools/create_email_bind_tables.sql";

let pass = 0, fail = 0;
function ok(cond, label, extra = "") {
  if (cond) { pass++; console.log(`  ✓ ${label}`); }
  else { fail++; console.log(`  ✗ ${label}${extra ? "  → " + extra : ""}`); }
}
function eq(actual, want, label) {
  ok(actual === want, label, `期望 ${JSON.stringify(want)}，实际 ${JSON.stringify(actual)}`);
}

async function freshDb() {
  const db = new PGlite();
  // Supabase 自带的角色，PGlite 里没有，先补上（SQL 里的 revoke/grant 需要它们存在）
  await db.exec(`create role anon; create role authenticated; create role service_role;`);
  await db.exec(readFileSync(SQL_PATH, "utf8"));
  return db;
}

const accA = "11111111-1111-1111-1111-111111111111";
const accB = "22222222-2222-2222-2222-222222222222";
const mail = "player@qq.com";

const start = (db, acc, email, hash, ttl = 600, limit = 10, gap = 0) =>
  db.query(`select public.email_start_send($1,$2,$3,$4,$5,$6) as r`,
    [acc, email, hash, ttl, limit, gap]).then((x) => x.rows[0].r);

const consume = (db, acc, email, hash, maxTries = 5) =>
  db.query(`select public.email_consume_code($1,$2,$3,$4) as r`,
    [acc, email, hash, maxTries]).then((x) => x.rows[0].r);

console.log("========== 1) 执行整份 SQL（DDL + plpgsql 语法）==========");
let db;
try {
  db = await freshDb();
  ok(true, "整份 SQL 在真实 Postgres 上执行成功（含两个 plpgsql 函数）");
} catch (e) {
  ok(false, "执行 SQL", String(e.message).split("\n").slice(0, 8).join(" | "));
  process.exit(1);
}

console.log("\n========== 2) 对照实验：故意破坏 plpgsql 函数体，必须被发现 ==========");
{
  const broken = readFileSync(SQL_PATH, "utf8")
    .replace("            'ok', false, 'reason', 'gap',", "            'ok', false, 'reason' 'gap',"); // 少个逗号
  let caught = false;
  try {
    const bdb = new PGlite();
    await bdb.exec(`create role anon; create role authenticated; create role service_role;`);
    await bdb.exec(broken);
  } catch (_) { caught = true; }
  ok(caught, "破坏 email_start_send 函数体后，执行会失败（证明本测试真在检查 plpgsql，不是只建表）");
}

console.log("\n========== 3) 每日上限 ==========");
{
  const d = await freshDb();
  const rs = [];
  for (let i = 0; i < 12; i++) rs.push(await start(d, accA, mail, "h" + i, 600, 10, 0));
  const okCount = rs.filter((r) => r.ok === true).length;
  eq(okCount, 10, "limit=10 时正好放行 10 次");
  eq(rs[10].reason, "daily_limit", "第 11 次被拒，原因是 daily_limit");
  eq(rs[11].reason, "daily_limit", "第 12 次仍被拒");
}

console.log("\n========== 4) 60 秒最小间隔 ==========");
{
  const d = await freshDb();
  const a = await start(d, accA, mail, "h1", 600, 10, 60);
  const b = await start(d, accA, mail, "h2", 600, 10, 60);
  eq(a.ok, true, "第一次发码放行");
  eq(b.reason, "gap", "紧接着第二次被间隔拦下");
  ok(Number(b.wait) > 0 && Number(b.wait) <= 60, `提示还需等待 ${b.wait} 秒（应在 1~60）`);
}

console.log("\n========== 5) 第一轮 bug 的端到端回归：验证成功不能把计数归零 ==========");
{
  const d = await freshDb();
  // limit=2 便于观察：发码→验证成功→再发码→验证成功→第三次必须被拒
  const c1 = await start(d, accA, mail, "codeA", 600, 2, 0);
  eq(c1.ok, true, "第 1 次发码放行");
  eq((await consume(d, accA, mail, "codeA")).ok, true, "第 1 个码验证成功");
  const c2 = await start(d, accA, mail, "codeB", 600, 2, 0);
  eq(c2.ok, true, "第 2 次发码放行（额度还剩 1）");
  eq((await consume(d, accA, mail, "codeB")).ok, true, "第 2 个码验证成功");
  const c3 = await start(d, accA, mail, "codeC", 600, 2, 0);
  eq(c3.reason, "daily_limit", "验证成功后计数没有归零，第 3 次仍被拒（这正是第一轮那个严重漏洞）");

  // 顺带确认审计日志行数确实只增不减：2 次放行各记 1 行；被拒的那次不记账
  const n = await d.query(`select count(*)::int as c from email_send_log where account_id = $1`, [accA]);
  eq(n.rows[0].c, 2, "审计日志有 2 行（2 次放行各 1 行；被拒的不记账），且验证成功没有删掉它们");
}

console.log("\n========== 6) 验证码：正确 / 错误 / 试错上限 ==========");
{
  const d = await freshDb();
  await start(d, accA, mail, "RIGHT", 600, 10, 0);
  const r1 = await consume(d, accA, mail, "RIGHT");
  eq(r1.ok, true, "正确的码验证成功");
  const r2 = await consume(d, accA, mail, "RIGHT");
  eq(r2.reason, "none", "用过的码立即作废，再验证返回 none（防重放）");

  await start(d, accA, mail, "RIGHT2", 600, 10, 0);
  const wrongs = [];
  for (let i = 0; i < 5; i++) wrongs.push(await consume(d, accA, mail, "WRONG" + i));
  eq(wrongs.filter((r) => r.reason === "wrong").length, 4, "前 4 次猜错返回 wrong");
  eq(wrongs[4].reason, "tries", "第 5 次猜错后码被作废，返回 tries（共 5 次尝试机会）");
  const after = await consume(d, accA, mail, "RIGHT2");
  eq(after.reason, "none", "试错超限后，原本正确的码也已不可用");
}

console.log("\n========== 7) 第二轮 finding 3 的修复：连发两次，旧的码仍可用 ==========");
{
  const d = await freshDb();
  await start(d, accA, mail, "OLD", 600, 10, 0);
  await start(d, accA, mail, "NEW", 600, 10, 0);
  const r = await consume(d, accA, mail, "OLD");
  eq(r.ok, true, "用先收到的那封（较旧的码）也能绑定成功，不再误报「验证码不对」");
}

console.log("\n========== 8) 过期分支（修掉的死分支）==========");
{
  const d = await freshDb();
  // ttl 传 -1 秒，立即过期
  await start(d, accA, mail, "STALE", -1, 10, 0);
  const r = await consume(d, accA, mail, "STALE");
  eq(r.reason, "expired", "全过期时返回 expired（修复前会误报 none）");
  const n = await d.query(`select count(*)::int as c from email_codes where account_id=$1`, [accA]);
  eq(n.rows[0].c, 0, "过期行已被顺手清理（解决垃圾行堆积）");

  const r2 = await consume(d, accA, mail, "X");
  eq(r2.reason, "none", "确实没发过码时才是 none");
}

console.log("\n========== 9) 并发：同一账号的请求被串行化 ==========");
{
  const d = await freshDb();
  // PGlite 是单连接，无法构造真并发；这里验证「判定与记账确实在数据库内一次完成」——
  // 即不存在「先查计数、后写日志」的两步窗口：单次调用就落了一行日志。
  const before = (await d.query(`select count(*)::int c from email_send_log`)).rows[0].c;
  const r = await start(d, accA, mail, "H", 600, 10, 0);
  const after = (await d.query(`select count(*)::int c from email_send_log`)).rows[0].c;
  eq(r.ok, true, "放行");
  eq(after - before, 1, "一次 RPC 调用内同时完成「判定 + 写审计日志」，不存在中间窗口");
  console.log("    ⚠ 真并发（多连接同时打）在 PGlite 上无法构造，此项证据强度有限，如实标注");
}

console.log("\n========== 10) 账号隔离 ==========");
{
  const d = await freshDb();
  await start(d, accA, mail, "A", 600, 1, 0);
  const b = await start(d, accB, mail, "B", 600, 1, 0);
  eq(b.ok, true, "账号 A 用完自己的额度，不影响账号 B");
  const a2 = await start(d, accA, mail, "A2", 600, 1, 0);
  eq(a2.reason, "daily_limit", "账号 A 自己的额度确实用完了");
}

console.log(`\n========== 汇总：${pass} PASS / ${fail} FAIL ==========`);
await db.close();
process.exit(fail === 0 ? 0 : 1);
