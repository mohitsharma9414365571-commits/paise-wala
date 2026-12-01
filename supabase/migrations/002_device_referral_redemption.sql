-- Paise Wala migration 002: device lock, real referrals, redemption slabs
-- (UPI + Google Play gift card, 1 per day), account deletion.
-- Run AFTER 001_coin_system.sql. Safe to re-run.
--
-- Tunable constants (change inside the functions below if you want):
--   referral reward = 200 Game Coins, friend must claim Daily Bonus on 3 days
--   slabs (Rs) = 10,20,...,100,200,500,1000     (100 coins = Rs 1)

begin;

-- ---------- wallet_transactions: allow 'referral' ----------
alter table public.wallet_transactions
  drop constraint if exists wallet_transactions_transaction_type_check;
alter table public.wallet_transactions
  add constraint wallet_transactions_transaction_type_check
  check (transaction_type in
    ('reward','withdrawal','withdrawal_refund','admin_adjustment','daily_bonus','referral'));

-- ---------- withdrawal_requests: payout method ----------
alter table public.withdrawal_requests
  add column if not exists method text not null default 'upi',
  add column if not exists gift_card_email text;

alter table public.withdrawal_requests
  drop constraint if exists withdrawal_requests_method_check;
alter table public.withdrawal_requests
  add constraint withdrawal_requests_method_check
  check (method in ('upi','play_gift_card'));

-- ---------- DEVICE LOCK: one device = one Gmail ----------
create table if not exists public.device_bindings (
  device_hash text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists device_bindings_user_idx on public.device_bindings (user_id);
alter table public.device_bindings enable row level security;
revoke all on public.device_bindings from anon, authenticated;

create or replace function public.bind_device(p_device_id text)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  uid uuid := auth.uid();
  h text;
  owner uuid;
begin
  if uid is null then raise exception 'Please login first'; end if;
  if p_device_id is null or length(btrim(p_device_id)) < 8 then
    raise exception 'Could not verify this device';
  end if;
  h := encode(sha256(convert_to(btrim(p_device_id), 'utf8')), 'hex');

  insert into device_bindings (device_hash, user_id) values (h, uid)
  on conflict (device_hash) do nothing;

  select user_id into owner from device_bindings where device_hash = h;
  if owner is distinct from uid then
    raise exception 'Only one Gmail account is allowed per device';
  end if;
  return jsonb_build_object('status', 'ok');
end $$;

-- internal guard used by money-related RPCs
create or replace function public.pw_require_device()
returns void language plpgsql security definer set search_path = public
as $$
begin
  if not exists (select 1 from device_bindings where user_id = auth.uid()) then
    raise exception 'Device not verified. Please update the app and login again.';
  end if;
end $$;

-- ---------- REFERRALS ----------
create or replace function public.pw_ensure_referral_code(p_user uuid)
returns text language plpgsql security definer set search_path = public
as $$
declare c text;
begin
  select referral_code into c from profiles where id = p_user;
  if c is not null and c <> '' then return c; end if;
  loop
    c := upper(substr(md5(random()::text || clock_timestamp()::text || p_user::text), 1, 8));
    begin
      update profiles set referral_code = c, updated_at = now()
       where id = p_user and (referral_code is null or referral_code = '');
      exit;
    exception when unique_violation then
      null; -- try another code
    end;
  end loop;
  select referral_code into c from profiles where id = p_user;
  return c;
end $$;

create or replace function public.get_referral_stats()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  uid uuid := auth.uid();
  code text;
  total int;
  qualified int;
  earned bigint;
  referred boolean;
begin
  if uid is null then raise exception 'Please login first'; end if;
  if not exists (select 1 from profiles where id = uid) then
    raise exception 'Profile not found';
  end if;
  code := pw_ensure_referral_code(uid);
  select count(*), count(*) filter (where status = 'qualified')
    into total, qualified from referrals where referrer_user_id = uid;
  select coalesce(sum(points), 0) into earned from wallet_transactions
   where user_id = uid and transaction_type = 'referral';
  select exists (select 1 from referrals where referred_user_id = uid) into referred;
  return jsonb_build_object(
    'code', code, 'total', total, 'qualified', qualified,
    'earned_coins', earned, 'already_referred', referred,
    'reward_coins', 200, 'required_claims', 3);
end $$;

create or replace function public.apply_referral_code(p_code text)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  uid uuid := auth.uid();
  referrer uuid;
  c text := upper(btrim(coalesce(p_code, '')));
begin
  if uid is null then raise exception 'Please login first'; end if;
  perform pw_require_device();
  if c = '' then raise exception 'Enter a referral code'; end if;
  if exists (select 1 from referrals where referred_user_id = uid) then
    raise exception 'A referral code was already applied to your account';
  end if;
  select id into referrer from profiles where referral_code = c;
  if referrer is null then raise exception 'Invalid referral code'; end if;
  if referrer = uid then raise exception 'You cannot use your own referral code'; end if;
  -- same device is impossible (one Gmail per device), but double-check
  if exists (
    select 1 from device_bindings a join device_bindings b on a.device_hash = b.device_hash
     where a.user_id = uid and b.user_id = referrer) then
    raise exception 'Referral not allowed on the same device';
  end if;
  insert into referrals (referrer_user_id, referred_user_id, status)
  values (referrer, uid, 'pending');
  return jsonb_build_object('status', 'applied');
end $$;

-- internal: called from claim_daily_bonus for the referred user
create or replace function public.pw_try_qualify_referral(p_referred uuid)
returns void language plpgsql security definer set search_path = public
as $$
declare r record; claims int;
begin
  select * into r from referrals
   where referred_user_id = p_referred and status = 'pending' for update;
  if not found then return; end if;
  select count(*) into claims from daily_bonus_claims where user_id = p_referred;
  if claims < 3 then return; end if;

  update referrals set status = 'qualified' where id = r.id;
  update wallets set points_balance = points_balance + 200, updated_at = now()
   where user_id = r.referrer_user_id;
  insert into wallet_transactions
    (user_id, transaction_type, points, description, reference_id, idempotency_key)
  values (r.referrer_user_id, 'referral', 200, 'Referral reward', r.id,
          md5('referral:' || r.id::text)::uuid)
  on conflict (user_id, idempotency_key) do nothing;
end $$;

-- ---------- re-define daily bonus + unlock with device guard / referral hook ----------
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
  perform pw_require_device();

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

  perform pw_try_qualify_referral(uid);

  return jsonb_build_object('streak_day', day_no, 'coins', coins, 'claim_date', today);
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
  perform pw_require_device();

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

-- ---------- REDEMPTION (UPI / Google Play gift card), 1 per IST day ----------
create or replace function public.request_redemption(
  p_amount_rupees int, p_method text, p_destination text, p_idempotency_key uuid)
returns uuid language plpgsql security definer set search_path = public
as $$
declare
  uid uuid := auth.uid();
  today date := (now() at time zone 'Asia/Kolkata')::date;
  dest text := btrim(coalesce(p_destination, ''));
  existing uuid;
  coins bigint;
  bal bigint;
  req_id uuid;
begin
  if uid is null then raise exception 'Please login first'; end if;
  if p_idempotency_key is null then raise exception 'Missing idempotency key'; end if;
  perform pw_require_device();

  if p_amount_rupees is null or p_amount_rupees not in
     (10,20,30,40,50,60,70,80,90,100,200,500,1000) then
    raise exception 'Invalid redemption amount';
  end if;
  if p_method is null or p_method not in ('upi','play_gift_card') then
    raise exception 'Invalid redemption method';
  end if;
  if p_method = 'upi' and dest !~ '^[A-Za-z0-9._-]{2,256}@[A-Za-z]{2,64}$' then
    raise exception 'Invalid UPI ID';
  end if;
  if p_method = 'play_gift_card' and
     (length(dest) > 254 or dest !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') then
    raise exception 'Invalid email address';
  end if;

  -- lock wallet: serialises concurrent requests by the same user
  perform 1 from wallets where user_id = uid for update;
  if not found then raise exception 'Wallet not found'; end if;

  select id into existing from withdrawal_requests
   where user_id = uid and idempotency_key = p_idempotency_key;
  if found then return existing; end if;

  if exists (
    select 1 from withdrawal_requests
     where user_id = uid and status <> 'rejected'
       and (created_at at time zone 'Asia/Kolkata')::date = today) then
    raise exception 'Only 1 redemption is allowed per day. Try again tomorrow.';
  end if;

  coins := p_amount_rupees::bigint * 100;
  select points_balance into bal from wallets where user_id = uid;
  if bal < coins then raise exception 'Insufficient Game Coins'; end if;

  update wallets set points_balance = points_balance - coins, updated_at = now()
   where user_id = uid;

  insert into withdrawal_requests
    (user_id, points, status, idempotency_key, method, upi_id, gift_card_email)
  values
    (uid, coins, 'pending', p_idempotency_key, p_method,
     case when p_method = 'upi' then dest end,
     case when p_method = 'play_gift_card' then dest end)
  returning id into req_id;

  insert into wallet_transactions
    (user_id, transaction_type, points, description, reference_id, idempotency_key)
  values (uid, 'withdrawal', coins,
          case when p_method = 'upi' then 'Redemption: Rs ' || p_amount_rupees || ' UPI'
               else 'Redemption: Rs ' || p_amount_rupees || ' Google Play gift card' end,
          req_id, gen_random_uuid());

  return req_id;
end $$;

-- ---------- DELETE ACCOUNT ----------
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public
as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Please login first'; end if;
  if exists (select 1 from withdrawal_requests where user_id = uid and status = 'pending') then
    raise exception 'You have a pending redemption. Wait until it is processed before deleting your account.';
  end if;
  delete from auth.users where id = uid;
end $$;

-- ---------- permissions ----------
revoke all on function
  public.bind_device(text), public.pw_require_device(),
  public.pw_ensure_referral_code(uuid), public.get_referral_stats(),
  public.apply_referral_code(text), public.pw_try_qualify_referral(uuid),
  public.claim_daily_bonus(), public.unlock_game(uuid),
  public.request_redemption(int,text,text,uuid), public.delete_my_account()
  from public, anon;

grant execute on function
  public.bind_device(text), public.get_referral_stats(),
  public.apply_referral_code(text), public.claim_daily_bonus(),
  public.unlock_game(uuid), public.request_redemption(int,text,text,uuid),
  public.delete_my_account()
  to authenticated;

-- internal helpers: not callable by clients
revoke all on function public.pw_require_device(), public.pw_ensure_referral_code(uuid),
  public.pw_try_qualify_referral(uuid) from authenticated;

-- Old withdrawal RPCs would bypass the new slabs / 1-per-day rule: close them.
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname in ('request_withdrawal', 'request_withdrawal_upi')
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.sig);
  end loop;
end $$;

commit;
