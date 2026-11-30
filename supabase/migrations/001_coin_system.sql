-- Paise Wala migration 001: Game Coins / Unlock Coins / Daily Bonus / Catalog /
-- Ad SSV / Provider events / Admin RPCs.
-- Safe to re-run. Does NOT touch existing RPCs (request_withdrawal,
-- admin_decide_withdrawal, submit_activity, admin_review_activity_submission).
--
-- DESIGN: wallets.points_balance is kept and now means GAME COINS (withdrawable).
-- New wallets.unlock_balance = UNLOCK COINS (never withdrawable).

begin;

-- ---------- admin helper (server-side role check) ----------
create or replace function public.pw_is_admin()
returns boolean language sql stable
set search_path = public
as $$
  select coalesce(auth.jwt() -> 'app_metadata' ->> 'role', '') = 'admin';
$$;

-- ---------- wallets: separate Unlock Coin balance ----------
alter table public.wallets
  add column if not exists unlock_balance bigint not null default 0;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'wallets_unlock_balance_check') then
    alter table public.wallets
      add constraint wallets_unlock_balance_check check (unlock_balance >= 0);
  end if;
end $$;

-- ---------- wallet_transactions: allow daily_bonus ----------
alter table public.wallet_transactions
  drop constraint if exists wallet_transactions_transaction_type_check;
alter table public.wallet_transactions
  add constraint wallet_transactions_transaction_type_check
  check (transaction_type in
    ('reward','withdrawal','withdrawal_refund','admin_adjustment','daily_bonus'));

-- ---------- withdrawal_requests: UPI id ----------
alter table public.withdrawal_requests add column if not exists upi_id text;

-- ---------- Unlock Coin ledger (separate from wallet_transactions) ----------
create table if not exists public.unlock_coin_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  tx_type text not null check (tx_type in ('ad_reward','game_unlock','admin_adjustment')),
  coins bigint not null check (coins > 0),   -- direction comes from tx_type
  description text not null,
  reference_id uuid,
  idempotency_key text not null,
  created_at timestamptz not null default now(),
  unique (user_id, idempotency_key)
);

-- ---------- Game / app catalog ----------
create table if not exists public.game_catalog (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  icon_url text,
  category text,
  download_url text,
  provider_ref text,
  is_active boolean not null default true,
  is_free boolean not null default false,   -- starter games (mark 15 of them)
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists game_catalog_active_idx on public.game_catalog (is_active, sort_order);

create table if not exists public.user_game_unlocks (
  user_id uuid not null references auth.users(id) on delete cascade,
  game_id uuid not null references public.game_catalog(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, game_id)
);

-- ---------- Daily bonus ----------
create table if not exists public.daily_bonus_claims (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  claim_date date not null,            -- India Standard Time calendar day
  streak_day integer not null check (streak_day between 1 and 7),
  coins integer not null check (coins > 0),
  created_at timestamptz not null default now(),
  unique (user_id, claim_date)
);

-- ---------- AdMob SSV verification records ----------
create table if not exists public.ad_reward_verifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  transaction_id text not null unique,   -- Google's unique transaction id
  ad_unit text,
  key_id text,
  reward_item text,
  reward_amount_reported text,           -- stored for audit only, never trusted
  status text not null default 'credited' check (status in ('credited','rejected')),
  created_at timestamptz not null default now()
);

-- ---------- Provider server-to-server events ----------
create table if not exists public.provider_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  event_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  task_id uuid not null references public.tasks(id) on delete restrict,
  payload jsonb,
  submission_id uuid,
  result text not null default 'submitted',
  created_at timestamptz not null default now(),
  unique (provider, event_id)
);

-- ---------- RLS + grants ----------
alter table public.unlock_coin_transactions enable row level security;
alter table public.game_catalog            enable row level security;
alter table public.user_game_unlocks       enable row level security;
alter table public.daily_bonus_claims      enable row level security;
alter table public.ad_reward_verifications enable row level security;
alter table public.provider_events         enable row level security;

revoke all on public.unlock_coin_transactions, public.game_catalog,
  public.user_game_unlocks, public.daily_bonus_claims,
  public.ad_reward_verifications, public.provider_events
  from anon, authenticated;

grant select on public.unlock_coin_transactions, public.user_game_unlocks,
  public.daily_bonus_claims to authenticated;

drop policy if exists "own unlock tx" on public.unlock_coin_transactions;
create policy "own unlock tx" on public.unlock_coin_transactions
  for select to authenticated using (auth.uid() = user_id);

drop policy if exists "own unlocks" on public.user_game_unlocks;
create policy "own unlocks" on public.user_game_unlocks
  for select to authenticated using (auth.uid() = user_id);

drop policy if exists "own daily claims" on public.daily_bonus_claims;
create policy "own daily claims" on public.daily_bonus_claims
  for select to authenticated using (auth.uid() = user_id);
-- game_catalog, ad_reward_verifications, provider_events: no client policies.
-- All access goes through SECURITY DEFINER functions below.

-- ---------- DAILY BONUS ----------
create or replace function public.get_daily_bonus_status()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  uid uuid := auth.uid();
  today date := (now() at time zone 'Asia/Kolkata')::date;
  last_claim record;
  rewards int[] := array[5,10,20,25,30,40,50];
  claimed_today boolean := false;
  claimed_upto int := 0;
  cur int := 1;
begin
  if uid is null then raise exception 'Please login first'; end if;

  select * into last_claim from daily_bonus_claims
   where user_id = uid order by claim_date desc limit 1;

  if found then
    if last_claim.claim_date = today then
      claimed_today := true;
      claimed_upto := last_claim.streak_day;
      cur := case when last_claim.streak_day = 7 then 1 else last_claim.streak_day + 1 end;
    elsif last_claim.claim_date = today - 1 and last_claim.streak_day < 7 then
      claimed_upto := last_claim.streak_day;
      cur := last_claim.streak_day + 1;
    end if;
  end if;

  return jsonb_build_object(
    'today', today,
    'claimed_today', claimed_today,
    'claimed_upto', claimed_upto,
    'current_day', cur,
    'rewards', to_jsonb(rewards)
  );
end $$;

create or replace function public.claim_daily_bonus()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  uid uuid := auth.uid();
  today date := (now() at time zone 'Asia/Kolkata')::date;
  rewards int[] := array[5,10,20,25,30,40,50];
  last_claim record;
  day_no int := 1;
  coins int;
  claim_id uuid;
begin
  if uid is null then raise exception 'Please login first'; end if;

  -- lock the wallet row: serialises concurrent claims by the same user
  perform 1 from wallets where user_id = uid for update;
  if not found then raise exception 'Wallet not found'; end if;

  if exists (select 1 from daily_bonus_claims where user_id = uid and claim_date = today) then
    raise exception 'Daily bonus already claimed today';
  end if;

  select * into last_claim from daily_bonus_claims
   where user_id = uid order by claim_date desc limit 1;
  if found then
    if last_claim.claim_date = today - 1 and last_claim.streak_day < 7 then
      day_no := last_claim.streak_day + 1;
    end if;
  end if;

  coins := rewards[day_no];

  insert into daily_bonus_claims (user_id, claim_date, streak_day, coins)
  values (uid, today, day_no, coins) returning id into claim_id;

  update wallets set points_balance = points_balance + coins, updated_at = now()
   where user_id = uid;

  insert into wallet_transactions
    (user_id, transaction_type, points, description, reference_id, idempotency_key)
  values
    (uid, 'daily_bonus', coins, 'Daily bonus - day ' || day_no, claim_id,
     md5('daily:' || uid::text || ':' || today::text)::uuid);

  return jsonb_build_object('streak_day', day_no, 'coins', coins, 'claim_date', today);
end $$;

-- ---------- CATALOG ----------
create or replace function public.get_catalog(
  p_search text default null, p_category text default null,
  p_limit int default 100, p_offset int default 0)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare uid uuid := auth.uid(); result jsonb;
begin
  if uid is null then raise exception 'Please login first'; end if;
  select coalesce(jsonb_agg(row_to_json(t)::jsonb order by t.sort_order, t.title), '[]'::jsonb)
    into result
  from (
    select g.id, g.title, g.description, g.icon_url, g.category, g.sort_order,
           (g.is_free or u.user_id is not null) as is_unlocked,
           case when (g.is_free or u.user_id is not null) then g.download_url else null end as download_url
      from game_catalog g
      left join user_game_unlocks u on u.game_id = g.id and u.user_id = uid
     where g.is_active
       and (p_category is null or g.category = p_category)
       and (p_search is null or g.title ilike '%' || p_search || '%')
     order by g.sort_order, g.title
     limit least(greatest(p_limit,1),200) offset greatest(p_offset,0)
  ) t;
  return result;
end $$;

create or replace function public.unlock_game(p_game_id uuid)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  uid uuid := auth.uid();
  g record;
  bal bigint;
begin
  if uid is null then raise exception 'Please login first'; end if;

  perform 1 from wallets where user_id = uid for update;
  if not found then raise exception 'Wallet not found'; end if;

  select * into g from game_catalog where id = p_game_id and is_active;
  if not found then raise exception 'Game not available'; end if;

  if g.is_free or exists (select 1 from user_game_unlocks where user_id = uid and game_id = p_game_id) then
    return jsonb_build_object('status','already_unlocked','charged',0);
  end if;

  select unlock_balance into bal from wallets where user_id = uid;
  if bal < 1 then raise exception 'Not enough Unlock Coins'; end if;

  update wallets set unlock_balance = unlock_balance - 1, updated_at = now() where user_id = uid;
  insert into user_game_unlocks (user_id, game_id) values (uid, p_game_id);
  insert into unlock_coin_transactions (user_id, tx_type, coins, description, reference_id, idempotency_key)
  values (uid, 'game_unlock', 1, 'Unlocked: ' || g.title, p_game_id, 'unlock:' || p_game_id::text);

  return jsonb_build_object('status','unlocked','charged',1,'unlock_balance',bal - 1);
end $$;

-- ---------- UPI WITHDRAWAL (new; old request_withdrawal left untouched) ----------
create or replace function public.request_withdrawal_upi(
  p_points bigint, p_upi_id text, p_idempotency_key uuid)
returns uuid language plpgsql security definer set search_path = public
as $$
declare
  uid uuid := auth.uid();
  existing uuid;
  bal bigint;
  req_id uuid;
  upi text := btrim(coalesce(p_upi_id,''));
begin
  if uid is null then raise exception 'Please login first'; end if;
  if p_idempotency_key is null then raise exception 'Missing idempotency key'; end if;
  if p_points is null or p_points < 1000 or p_points % 100 <> 0 then
    raise exception 'Minimum 1000 coins, in multiples of 100 (100 coins = Rs 1)';
  end if;
  if upi !~ '^[A-Za-z0-9._-]{2,256}@[A-Za-z]{2,64}$' then
    raise exception 'Invalid UPI ID';
  end if;

  perform 1 from wallets where user_id = uid for update;
  if not found then raise exception 'Wallet not found'; end if;

  select id into existing from withdrawal_requests
   where user_id = uid and idempotency_key = p_idempotency_key;
  if found then return existing; end if;

  select points_balance into bal from wallets where user_id = uid;
  if bal < p_points then raise exception 'Insufficient Game Coins'; end if;

  update wallets set points_balance = points_balance - p_points, updated_at = now()
   where user_id = uid;

  insert into withdrawal_requests (user_id, points, status, idempotency_key, upi_id)
  values (uid, p_points, 'pending', p_idempotency_key, upi)
  returning id into req_id;

  insert into wallet_transactions
    (user_id, transaction_type, points, description, reference_id, idempotency_key)
  values (uid, 'withdrawal', p_points, 'Withdrawal request (UPI)', req_id, gen_random_uuid());

  return req_id;
end $$;

-- ---------- SERVER-ONLY: ad reward credit (called by Edge Function) ----------
create or replace function public.credit_ad_reward(
  p_user_id uuid, p_transaction_id text, p_ad_unit text, p_key_id text,
  p_reward_item text, p_reward_amount text)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare vid uuid;
begin
  if p_transaction_id is null or length(p_transaction_id) = 0 then
    raise exception 'Missing transaction id';
  end if;
  perform 1 from wallets where user_id = p_user_id for update;
  if not found then raise exception 'Wallet not found'; end if;

  insert into ad_reward_verifications
    (user_id, transaction_id, ad_unit, key_id, reward_item, reward_amount_reported)
  values (p_user_id, p_transaction_id, p_ad_unit, p_key_id, p_reward_item, p_reward_amount)
  on conflict (transaction_id) do nothing
  returning id into vid;

  if vid is null then
    return jsonb_build_object('status','duplicate');
  end if;

  -- amount is ALWAYS 1, whatever the callback reports
  update wallets set unlock_balance = unlock_balance + 1, updated_at = now()
   where user_id = p_user_id;
  insert into unlock_coin_transactions
    (user_id, tx_type, coins, description, reference_id, idempotency_key)
  values (p_user_id, 'ad_reward', 1, 'Rewarded ad completed', vid, 'ad:' || p_transaction_id);

  return jsonb_build_object('status','credited');
end $$;

-- ---------- SERVER-ONLY: provider completion event -> pending submission ----------
create or replace function public.record_provider_event(
  p_provider text, p_event_id text, p_user_id uuid, p_task_id uuid, p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare ev uuid; sub uuid;
begin
  if not exists (select 1 from tasks where id = p_task_id and is_active) then
    raise exception 'Task not active';
  end if;

  insert into provider_events (provider, event_id, user_id, task_id, payload)
  values (p_provider, p_event_id, p_user_id, p_task_id, p_payload)
  on conflict (provider, event_id) do nothing
  returning id into ev;
  if ev is null then return jsonb_build_object('status','duplicate'); end if;

  begin
    insert into activity_submissions (task_id, user_id, proof, status)
    values (p_task_id, p_user_id, 'provider:' || p_provider || ':' || p_event_id, 'pending')
    returning id into sub;
    update provider_events set submission_id = sub where id = ev;
  exception when unique_violation then
    update provider_events set result = 'already_submitted' where id = ev;
    return jsonb_build_object('status','already_submitted');
  end;

  return jsonb_build_object('status','submitted','submission_id',sub);
end $$;

-- ---------- ADMIN RPCs ----------
create or replace function public.admin_list_game_submissions(p_status text default 'pending')
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if not pw_is_admin() then raise exception 'Admin access required'; end if;
  return (select coalesce(jsonb_agg(row_to_json(t)::jsonb order by t.created_at desc), '[]'::jsonb)
    from (
      select s.id, s.user_id, s.task_id, k.title as task_title, k.points as reward_points,
             s.proof, s.status, s.review_note, s.reviewed_at, s.created_at,
             p.display_name, p.email
        from activity_submissions s
        join tasks k on k.id = s.task_id
        left join profiles p on p.id = s.user_id
       where p_status is null or s.status = p_status
       order by s.created_at desc limit 200) t);
end $$;

create or replace function public.admin_list_games()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if not pw_is_admin() then raise exception 'Admin access required'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(g) order by g.sort_order, g.title), '[]'::jsonb)
            from game_catalog g);
end $$;

create or replace function public.admin_upsert_game(
  p_id uuid, p_title text, p_description text, p_icon_url text, p_category text,
  p_download_url text, p_provider_ref text, p_is_active boolean,
  p_is_free boolean, p_sort_order int)
returns uuid language plpgsql security definer set search_path = public
as $$
declare gid uuid;
begin
  if not pw_is_admin() then raise exception 'Admin access required'; end if;
  if p_title is null or btrim(p_title) = '' then raise exception 'Title required'; end if;
  if p_id is null then
    insert into game_catalog (title, description, icon_url, category, download_url,
                              provider_ref, is_active, is_free, sort_order)
    values (btrim(p_title), p_description, p_icon_url, p_category, p_download_url,
            p_provider_ref, coalesce(p_is_active,true), coalesce(p_is_free,false),
            coalesce(p_sort_order,0))
    returning id into gid;
  else
    update game_catalog set title = btrim(p_title), description = p_description,
      icon_url = p_icon_url, category = p_category, download_url = p_download_url,
      provider_ref = p_provider_ref, is_active = coalesce(p_is_active,is_active),
      is_free = coalesce(p_is_free,is_free), sort_order = coalesce(p_sort_order,sort_order),
      updated_at = now()
    where id = p_id returning id into gid;
    if gid is null then raise exception 'Game not found'; end if;
  end if;
  return gid;
end $$;

create or replace function public.admin_list_coin_transactions(p_limit int default 100)
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if not pw_is_admin() then raise exception 'Admin access required'; end if;
  return (select coalesce(jsonb_agg(row_to_json(t)::jsonb order by t.created_at desc), '[]'::jsonb)
    from (
      select 'game_coins' as wallet, user_id, transaction_type as tx_type, points as coins,
             description, created_at from wallet_transactions
      union all
      select 'unlock_coins', user_id, tx_type, coins, description, created_at
        from unlock_coin_transactions
      order by created_at desc limit least(greatest(p_limit,1),500)) t);
end $$;

create or replace function public.admin_list_daily_claims(p_limit int default 100)
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if not pw_is_admin() then raise exception 'Admin access required'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(c) order by c.created_at desc), '[]'::jsonb)
    from (select * from daily_bonus_claims order by created_at desc
          limit least(greatest(p_limit,1),500)) c);
end $$;

create or replace function public.admin_list_ad_verifications(p_limit int default 100)
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if not pw_is_admin() then raise exception 'Admin access required'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(a) order by a.created_at desc), '[]'::jsonb)
    from (select * from ad_reward_verifications order by created_at desc
          limit least(greatest(p_limit,1),500)) a);
end $$;

-- ---------- function permissions ----------
revoke all on function
  public.get_daily_bonus_status(), public.claim_daily_bonus(),
  public.get_catalog(text,text,int,int), public.unlock_game(uuid),
  public.request_withdrawal_upi(bigint,text,uuid),
  public.credit_ad_reward(uuid,text,text,text,text,text),
  public.record_provider_event(text,text,uuid,uuid,jsonb),
  public.admin_list_game_submissions(text), public.admin_list_games(),
  public.admin_upsert_game(uuid,text,text,text,text,text,text,boolean,boolean,int),
  public.admin_list_coin_transactions(int), public.admin_list_daily_claims(int),
  public.admin_list_ad_verifications(int)
  from public, anon;

grant execute on function
  public.get_daily_bonus_status(), public.claim_daily_bonus(),
  public.get_catalog(text,text,int,int), public.unlock_game(uuid),
  public.request_withdrawal_upi(bigint,text,uuid),
  public.admin_list_game_submissions(text), public.admin_list_games(),
  public.admin_upsert_game(uuid,text,text,text,text,text,text,boolean,boolean,int),
  public.admin_list_coin_transactions(int), public.admin_list_daily_claims(int),
  public.admin_list_ad_verifications(int)
  to authenticated;

-- server-only (Edge Functions with service_role key)
revoke all on function public.credit_ad_reward(uuid,text,text,text,text,text) from authenticated;
revoke all on function public.record_provider_event(text,text,uuid,uuid,jsonb) from authenticated;
grant execute on function public.credit_ad_reward(uuid,text,text,text,text,text) to service_role;
grant execute on function public.record_provider_event(text,text,uuid,uuid,jsonb) to service_role;

commit;
