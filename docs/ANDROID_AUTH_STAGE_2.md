# Android authentication — Stage 2

## Goal

Allow an existing Telegram player to authorize the Android app without creating another Supabase Auth user or changing the player's UUID.

## Pairing flow

1. The player is already signed in to the game in Telegram.
2. The Telegram client calls `createAndroidLinkCode()` using its current Supabase access token.
3. The `android-auth` Edge Function verifies that token with Supabase Auth and confirms that the account uses the existing Telegram account format.
4. The function returns a random 6-character code. Only its SHA-256 hash is stored in `public.android_link_codes`. The code expires after 10 minutes, and issuing a new code invalidates the previous unused code for that player.
5. The Android client calls `loginWithAndroidCode(code)`.
6. The Edge Function atomically consumes the code, looks up the same Supabase Auth user, and creates a normal Supabase session for that user.
7. The Android client stores the returned session through the existing Supabase client. The player's profile and game data remain attached to the original UUID.

## Security properties

- The raw pairing code is returned once and is never stored in the database.
- The code has 6 characters from a 32-character alphabet (30 bits of entropy); a database-backed limit allows at most 10 redemption attempts per IP hash in each 10-minute window.
- Codes expire after 10 minutes and can be redeemed only once. Redemption is limited to 10 attempts per hashed client IP per 10-minute window.
- A unique partial index permits only one unused code per player.
- Code consumption is one atomic `UPDATE ... RETURNING`, so simultaneous redemption attempts cannot both succeed.
- The code table has RLS enabled and grants no table access to `anon` or `authenticated`; only the service role can access it.
- The consume RPC is executable only by `service_role`.
- The Edge Function gateway has JWT verification disabled only because redemption is intentionally unauthenticated; `create_code` independently validates the caller's Supabase access token, while `redeem_code` requires a one-time code protected by a database-backed limit of 10 attempts per IP hash per 10-minute window.
- No service-role key is included in client code.

## Files

- `supabase/migrations/20261202223000_android_account_linking.sql`
- `supabase/functions/android-auth/index.ts`
- `web/src/android-auth.js`
- `supabase/tests/android_auth_test.sql`

## Deliberate limitations

- The Telegram profile now includes a button to create and copy a pairing code. The Capacitor Android app shows a dedicated sign-in screen when no valid Supabase session is stored. After a successful first login, the session is reused on later launches.
- This change does not deploy the migration or Edge Function to production.
- The Telegram authentication function, main game HTML, player data, and Scriptable admin panel are not modified.
- Android login should be tested against a staging/local environment before enabling the production migration and deploying the Edge Function.


## Telegram button availability

The pairing button is part of this Stage 2 branch. It will appear in the Telegram profile only after Stage 1 and Stage 2 are merged in order and the GitHub Pages deployment publishes the updated `index.html`. Until then, the currently published Telegram game cannot show it.
