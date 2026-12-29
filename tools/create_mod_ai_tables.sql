-- AI 模组生成：按账号的每日额度
-- 用法：Supabase Dashboard → SQL Editor → 粘贴整段 → Run（只需执行一次）
-- 说明：
--   1. Edge Function「mod-ai」用 service_role 调用这里的函数；
--   2. anon / authenticated 没有任何权限，客户端改不了自己的用量；
--   3. 日期按北京时间（UTC+8）切分，每天 0 点重置。

create table if not exists public.mod_ai_usage (
    username text not null,                 -- game_accounts.username
    day date not null,                      -- 北京时间日期
    count int not null default 0,           -- 当天已用次数
    updated_at timestamptz not null default now(),
    primary key (username, day)
);

alter table public.mod_ai_usage enable row level security;
-- 故意不创建任何 RLS 策略：只有 service_role 能读写。

revoke all on public.mod_ai_usage from anon, authenticated;
grant select, insert, update, delete on public.mod_ai_usage to service_role;

-- 原子扣额度：成功返回当天已用次数（1..limit），超限返回 -1
create or replace function public.mod_ai_take_quota(
    p_username text,
    p_day date,
    p_limit int
)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
    n int;
begin
    if p_limit <= 0 then
        return -1;
    end if;

    insert into public.mod_ai_usage (username, day, count)
    values (p_username, p_day, 1)
    on conflict (username, day) do update
        set count = public.mod_ai_usage.count + 1,
            updated_at = now()
    returning count into n;

    if n > p_limit then
        update public.mod_ai_usage
           set count = count - 1,
               updated_at = now()
         where username = p_username and day = p_day;
        return -1;
    end if;

    return n;
end;
$$;

-- 生成失败时退回一次额度
create or replace function public.mod_ai_refund_quota(
    p_username text,
    p_day date
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    update public.mod_ai_usage
       set count = greatest(0, count - 1),
           updated_at = now()
     where username = p_username and day = p_day;
end;
$$;

revoke all on function public.mod_ai_take_quota(text, date, int) from public, anon, authenticated;
revoke all on function public.mod_ai_refund_quota(text, date) from public, anon, authenticated;
grant execute on function public.mod_ai_take_quota(text, date, int) to service_role;
grant execute on function public.mod_ai_refund_quota(text, date) to service_role;

-- 可选：看看今天每个人的用量
-- select * from public.mod_ai_usage where day = (now() at time zone 'Asia/Shanghai')::date order by count desc;
