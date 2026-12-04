-- Paise Wala migration 003: fix UPI validation regex crash.
-- The previous pattern used {2,256}; PostgreSQL regex repetition bounds can
-- reject that upper bound with "invalid repetition count(s)".
-- Run this in Supabase SQL Editor after migrations 001 and 002.

begin;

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
  -- UPI handle: local part + @ + provider handle; no large bounded quantifier.
  if p_method = 'upi' and
     (length(dest) < 5 or length(dest) > 100 or dest !~ '^[A-Za-z0-9._-]+@[A-Za-z]+$') then
    raise exception 'Invalid UPI ID';
  end if;
  if p_method = 'play_gift_card' and
     (length(dest) > 254 or dest !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') then
    raise exception 'Invalid email address';
  end if;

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
  if length(upi) < 5 or length(upi) > 100 or
     upi !~ '^[A-Za-z0-9._-]+@[A-Za-z]+$' then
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

revoke all on function public.request_redemption(int,text,text,uuid) from public, anon;
revoke all on function public.request_withdrawal_upi(bigint,text,uuid) from public, anon;
grant execute on function public.request_redemption(int,text,text,uuid) to authenticated;
grant execute on function public.request_withdrawal_upi(bigint,text,uuid) to authenticated;

commit;
