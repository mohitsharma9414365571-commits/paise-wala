# Paise Wala update - setup guide

## 1. Database (done once)
Supabase SQL Editor -> run `supabase/migrations/001_coin_system.sql`.

## 2. Add games
Admin tab -> Catalog -> "+" . Add REAL entries only (title, download URL...).
Mark 15 as "Free starter" - these are unlocked for every user. Others cost 1 Unlock Coin.

## 3. Edge Functions (Termux)
    pkg install nodejs-lts
    npm i -g supabase          # if CLI install fails in Termux, use a PC or GitHub Codespaces
    supabase login
    supabase link --project-ref vrqbduutxihfaoewmnwj
    supabase functions deploy admob-ssv --no-verify-jwt
    supabase functions deploy provider-callback --no-verify-jwt
    supabase secrets set ADMOB_AD_UNIT_ID=ca-app-pub-2655686835423698/9150004693
    supabase secrets set PROVIDER_SECRETS='{"yourProvider":"long-random-secret"}'

## 4. AdMob console
Rewarded ad unit -> Server-side verification -> enable, callback URL:
  https://vrqbduutxihfaoewmnwj.supabase.co/functions/v1/admob-ssv

## 5. Build
Push to GitHub `main` -> Actions builds the debug APK (uses Google TEST ad unit).
Release with real ads: build with `--dart-define=USE_REAL_ADS=true`.
Note: test ad units do not trigger YOUR SSV callback, so Unlock Coins are only
credited end-to-end with the real unit (add your phone as an AdMob test device).

## Secrets (names only)
- SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY : injected into Edge Functions automatically
- ADMOB_AD_UNIT_ID, PROVIDER_SECRETS      : you set with `supabase secrets set`
- PAISE_WALA_DEBUG_KEYSTORE_BASE64        : existing GitHub secret

## Update 2: device lock, referrals, redemption slabs, profile pages
1. Supabase SQL Editor -> run `supabase/migrations/002_device_referral_redemption.sql`
   (after 001). It also closes the old request_withdrawal RPCs so the
   1-redemption-per-day rule and fixed slabs cannot be bypassed.
2. Push the Flutter code; GitHub Actions builds the APK.
3. Install, log in once (this binds the device), then test.

Tunable values (inside the SQL functions): referral reward 200 coins and 3 daily-bonus
days; slabs Rs 10..100 (step 10), 200, 500, 1000; 1 redemption per IST day
(rejected requests do not count). Support email: `kSupportEmail` in
`lib/pages/profile_pages.dart`.
