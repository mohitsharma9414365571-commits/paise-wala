# Backend setup (Supabase)

1. SQL Editor -> paste `migrations/001_coin_system.sql` -> Run.
2. Add real games: Admin tab in app, or SQL `select admin_upsert_game(...)` as admin.
   Mark 15 entries `is_free = true` (these are the starter games for every user).
3. Edge Functions (Supabase CLI):
   supabase functions deploy admob-ssv --no-verify-jwt
   supabase functions deploy provider-callback --no-verify-jwt
   supabase secrets set ADMOB_AD_UNIT_ID=<your rewarded unit id>
   supabase secrets set PROVIDER_SECRETS='{"providerName":"secret"}'
4. AdMob console -> your rewarded ad unit -> enable Server-side verification,
   callback URL: https://<project-ref>.supabase.co/functions/v1/admob-ssv
SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY are injected automatically; never put
the service-role key in Flutter code or Git.
