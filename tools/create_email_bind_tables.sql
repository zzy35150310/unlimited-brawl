-- 账号绑定邮箱 + 邮箱验证码
-- 用法：Supabase Dashboard → SQL Editor → 粘贴整段 → Run（只需执行一次）
--
-- 设计要点（都很重要，别改）：
--   1. 邮箱**不放进 game_accounts**。那张表目前 anon 键可读（客户端登录要查它），
--      邮箱跟进去就等于全网公开。这里用独立的 account_emails，RLS 开启且不建任何策略，
--      anon / authenticated 一行都读不到，只有 Edge Function 用 service_role 能访问。
--   2. 验证码只存 SHA-256(盐 + 账号 + 邮箱 + 验证码)，盐存在服务端 Secret EMAIL_CODE_SALT。
--      即使这张表被拖走，也无法从哈希反推出 6 位码（6 位数直接暴破只要 100 万次）。
--   3. 绑定动作（写 email / verified）只由 Edge Function 执行。客户端无法自己把自己
--      标成「已验证」——它连这两张表都没有任何权限。

-- ---------- 已绑定的邮箱 ----------
create table if not exists public.account_emails (
    account_id uuid primary key,                    -- game_accounts.id
    email      text not null,
    verified   boolean not null default false,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists account_emails_email_idx
    on public.account_emails (lower(email));

-- 一个邮箱只能绑一个账号。
-- 不加这条的话，将来做「忘记密码」会不知道到底该找回哪个账号。
-- 注意是表达式唯一索引：绑定重复邮箱时 PostgREST 会返回 409，函数里已做友好提示。
create unique index if not exists account_emails_email_uniq
    on public.account_emails (lower(email));

-- ---------- 待校验的验证码 ----------
create table if not exists public.email_codes (
    id         bigserial primary key,
    account_id uuid not null,
    email      text not null,
    purpose    text not null default 'bind',        -- 预留：以后找回密码用 'reset'
    code_hash  text not null,
    expires_at timestamptz not null,
    tries      int not null default 0,
    created_at timestamptz not null default now()
);

create index if not exists email_codes_lookup_idx
    on public.email_codes (account_id, email, created_at desc);

-- ---------- 发信审计日志（只增不删）----------
-- ⚠ 这张表是限流的唯一依据，**任何代码路径都不许删除它的行**。
--   教训：最初限流是统计 email_codes 的行数，而「验证成功」会清掉验证码行，
--   于是「发几封 → 验证一次 → 计数归零 → 再来」就能无限绕过每天上限。
--   发信失败也照样占额度（否则可以故意发到会被拒收的地址来退款额度）。
create table if not exists public.email_send_log (
    id         bigserial primary key,
    account_id uuid not null,
    email      text not null,
    sent_ok    boolean,                            -- null=进行中，true/false=结果（仅排查用，不参与限流）
    sent_at    timestamptz not null default now()
);

create index if not exists email_send_log_account_idx
    on public.email_send_log (account_id, sent_at desc);

-- ---------- 锁死权限 ----------
alter table public.account_emails enable row level security;
alter table public.email_codes    enable row level security;
alter table public.email_send_log enable row level security;
-- 故意不创建任何 RLS 策略：anon / authenticated 没有任何权限，只有 service_role 能读写。

-- anon / authenticated 显式回收；public 也一并回收（PostgreSQL 新建表默认对 PUBLIC 有授权，
-- 只 revoke anon/authenticated 会漏掉这一层）。RLS 是主防线，这里是纵深防御。
revoke all on public.account_emails from anon, authenticated, public;
revoke all on public.email_codes    from anon, authenticated, public;
revoke all on public.email_send_log from anon, authenticated, public;

grant select, insert, update, delete on public.account_emails to service_role;
grant select, insert, update, delete on public.email_codes    to service_role;
grant select, insert, update, delete on public.email_send_log to service_role;
grant usage, select on sequence public.email_codes_id_seq     to service_role;
grant usage, select on sequence public.email_send_log_id_seq  to service_role;

-- ======================================================================
-- 两个原子操作
--
-- 为什么必须放进数据库，而不是在 Edge Function 里用几次 HTTP 拼：
--   1. 「先 SELECT 计数、再 INSERT 记账」是两步，并发请求会同时读到 count<10
--      而全部放行 —— 每天 10 次的上限被并发绕过（TOCTOU）。
--   2. 「读出 tries 再写回 tries+1」同样是读-改-写，并发猜错只算 1 次，
--      削弱「同一码最多试 5 次」。
-- 用行级咨询锁把同一个账号的请求串行化，检查与写入就在一个事务里完成。
-- ======================================================================

-- 取一个发送名额：检查每日上限与最小间隔 → 写审计日志 → 写验证码。
-- 返回 {"ok":true,"log_id":N} 或 {"ok":false,"reason":"daily_limit"|"gap","wait":秒}
create or replace function public.email_start_send(
    p_account_id  uuid,
    p_email       text,
    p_code_hash   text,
    p_code_ttl    int,
    p_daily_limit int,
    p_gap_sec     int
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    v_day_start timestamptz;
    v_count     int;
    v_last      timestamptz;
    v_id        bigint;
begin
    -- 同一账号串行化：并发请求在这里排队，逐个判定
    perform pg_advisory_xact_lock(hashtext('email_code'), hashtext(p_account_id::text));

    -- 顺手清掉这个邮箱已过期的验证码（避免垃圾行长期堆积）
    delete from email_codes
     where account_id = p_account_id and email = p_email and expires_at < now();

    -- 北京时间（固定 UTC+8，无夏令时）当天 0 点，换算回 UTC 时间戳
    v_day_start := date_trunc('day', now() at time zone 'Asia/Shanghai') at time zone 'Asia/Shanghai';

    select count(*), max(sent_at) into v_count, v_last
      from email_send_log
     where account_id = p_account_id and sent_at >= v_day_start;

    if v_count >= p_daily_limit then
        return jsonb_build_object('ok', false, 'reason', 'daily_limit', 'count', v_count);
    end if;
    if v_last is not null and now() - v_last < make_interval(secs => p_gap_sec) then
        return jsonb_build_object(
            'ok', false, 'reason', 'gap',
            'wait', p_gap_sec - floor(extract(epoch from (now() - v_last)))::int);
    end if;

    -- 记账：只增不删。发信失败也照样占额度（否则可以故意发到会被拒收的地址来退款额度）
    insert into email_send_log (account_id, email)
    values (p_account_id, p_email)
    returning id into v_id;

    insert into email_codes (account_id, email, purpose, code_hash, expires_at, tries)
    values (p_account_id, p_email, 'bind', p_code_hash,
            now() + make_interval(secs => p_code_ttl), 0);

    return jsonb_build_object('ok', true, 'log_id', v_id);
end;
$$;

-- 消费一个验证码：比对 + 原子递增试错次数 + 清理。命中即作废该条。
-- 返回 {"ok":true} 或 {"ok":false,"reason":"none"|"expired"|"wrong"|"tries"}
-- 注意：会比对**所有仍在有效期内的码**，所以玩家连点两次「发送验证码」后，
--      用先收到的那封也能绑上（旧版本只比对最新一条，会误报「验证码不对」）。
create or replace function public.email_consume_code(
    p_account_id uuid,
    p_email      text,
    p_code_hash  text,
    p_max_tries  int
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    v_hit_id     bigint;
    v_had_expired boolean;
begin
    perform pg_advisory_xact_lock(hashtext('email_code'), hashtext(p_account_id::text));

    -- 先记下「有没有过期的」，再删。否则全过期时会掉进下面的 'none' 分支，
    -- 提示玩家「还没发过验证码」，与实际（发过但过期了）不符。
    select exists (
        select 1 from email_codes
         where account_id = p_account_id and email = p_email and expires_at < now()
    ) into v_had_expired;

    delete from email_codes
     where account_id = p_account_id and email = p_email and expires_at < now();

    if not exists (
        select 1 from email_codes
         where account_id = p_account_id and email = p_email and purpose = 'bind'
    ) then
        return jsonb_build_object(
            'ok', false, 'reason', case when v_had_expired then 'expired' else 'none' end);
    end if;

    select id into v_hit_id
      from email_codes
     where account_id = p_account_id and email = p_email and purpose = 'bind'
       and expires_at >= now() and code_hash = p_code_hash and tries < p_max_tries
     order by created_at desc
     limit 1;

    if v_hit_id is not null then
        delete from email_codes where id = v_hit_id;   -- 用掉的码立即作废，防重放
        return jsonb_build_object('ok', true);
    end if;

    -- 没命中：给每个仍在有效期内的码各记一次错（原子递增，不是读-改-写）
    update email_codes set tries = tries + 1
     where account_id = p_account_id and email = p_email and purpose = 'bind'
       and expires_at >= now();

    -- 试错超限的立刻清掉，不留可用码
    delete from email_codes
     where account_id = p_account_id and email = p_email and tries >= p_max_tries;

    if not exists (
        select 1 from email_codes
         where account_id = p_account_id and email = p_email and purpose = 'bind'
           and expires_at >= now()
    ) then
        return jsonb_build_object('ok', false, 'reason', 'tries');
    end if;

    return jsonb_build_object('ok', false, 'reason', 'wrong');
end;
$$;

-- 两个函数都只给 service_role 用
revoke all on function public.email_start_send(uuid, text, text, int, int, int)
    from anon, authenticated, public;
revoke all on function public.email_consume_code(uuid, text, text, int)
    from anon, authenticated, public;
grant execute on function public.email_start_send(uuid, text, text, int, int, int) to service_role;
grant execute on function public.email_consume_code(uuid, text, text, int) to service_role;

-- ---------- 自检（可选，跑完想确认就执行这几行）----------
-- select relname, relrowsecurity from pg_class
--   where relname in ('account_emails','email_codes');   -- relrowsecurity 都应为 true
-- select grantee, privilege_type from information_schema.role_table_grants
--   where table_name = 'account_emails';                 -- 应只见 service_role
