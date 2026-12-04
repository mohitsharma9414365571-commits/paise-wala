# AYET Offerwall integration status

The app currently lists games from `public.game_catalog` via `get_catalog()` and opens each approved `download_url`. The provider callback Edge Function is already scaffolded at `supabase/functions/provider-callback/index.ts`; it verifies HMAC signatures and records a pending provider event.

AYET placement #26733 is still under review. Do not put an AYET secret/API key in Flutter or commit it to Git. After AYET approves the placement and supplies its official integration guide/credentials:

1. Confirm whether AYET supplies an Offerwall URL, client-side SDK, or server-to-server callback.
2. Store private credentials as Supabase Edge Function secrets, never in `lib/`.
3. Configure the provider callback secret in `PROVIDER_SECRETS` and deploy `provider-callback` only after the callback signature format is confirmed against AYET docs.
4. Add only verified offers/games to `game_catalog` (or the documented AYET offer feed) so the app retains its own cards, search, and navigation UI.
5. Credit rewards only after a verified, unique callback; keep event IDs idempotent and review suspicious conversions.

No AYET API key or endpoint has been fabricated in this project. The placement is currently under review, so the live wall is intentionally not enabled yet.
