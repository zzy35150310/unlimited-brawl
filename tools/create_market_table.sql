-- 玩家寄卖市场表（道具 + 模组）
-- 用法：Supabase Dashboard → SQL Editor → 粘贴整段 → Run（只需执行一次）
-- 说明：
--   kind='item' 时，item_id 是 dog_milk / eyemask 等道具 id；
--   kind='mod'  时，item_id 是模组 id，payload 里存完整模组（名字/描述/效果数值）。
--   卖家下次打开市场会自动领取已卖出商品的网梗币。

create table if not exists public.market_listings (
    id uuid primary key default gen_random_uuid(),
    seller_account_id uuid not null,          -- 卖家 game_accounts.id
    seller_name text not null default '',     -- 卖家昵称（展示用）
    item_id text not null,                    -- 道具 id 或模组 id
    item_name text not null default '',       -- 显示名
    kind text not null default 'item',        -- item / mod
    payload jsonb not null default '{}'::jsonb, -- 模组的完整定义（道具为空）
    price int not null check (price between 1 and 999),
    sold boolean not null default false,      -- 是否已被买走
    claimed boolean not null default false,   -- 卖家是否已领取这笔收入
    buyer_account_id uuid,
    buyer_name text,
    created_at timestamptz not null default now()
);

-- 兼容已经执行过旧版 SQL 的数据库：补上模组相关字段
alter table public.market_listings add column if not exists kind text not null default 'item';
alter table public.market_listings add column if not exists payload jsonb not null default '{}'::jsonb;

-- 行级安全：与现有表保持一致的开放策略（客户端使用 publishable key）
alter table public.market_listings enable row level security;

drop policy if exists "market read" on public.market_listings;
create policy "market read" on public.market_listings
    for select using (true);

drop policy if exists "market insert" on public.market_listings;
create policy "market insert" on public.market_listings
    for insert with check (true);

drop policy if exists "market update" on public.market_listings;
create policy "market update" on public.market_listings
    for update using (true) with check (true);

drop policy if exists "market delete" on public.market_listings;
create policy "market delete" on public.market_listings
    for delete using (true);

-- 查询加速：只查未售出的挂单
create index if not exists market_listings_unsold_idx
    on public.market_listings (sold, created_at desc);

create index if not exists market_listings_kind_idx
    on public.market_listings (kind, sold, created_at desc);
