# Telegram confirmation for the standalone iOS app

**Backend status (2026-12-03):** the database migration and `ios-telegram-link` Edge Function have been deployed to the production Supabase project. The Telegram webhook is registered and `getWebhookInfo` confirms the expected function URL. The iOS client sign-in screen is implemented on the `ios-telegram-bot-link-2026-12` branch; it is not merged or released yet. A simulator build still needs to pass before device testing.

## What it does

1. The iOS app calls \`create_request\`. The function creates a cryptographically random, five-minute challenge, stores only its SHA-256 hash, and returns a Telegram deep link.
2. The user opens the bot link. The bot accepts the start command only in a private chat and only if that Telegram ID already has a row in \`public.profiles\`.
3. The bot displays explicit Confirm / Cancel buttons. The callback sender must match the Telegram ID that opened the challenge.
4. On confirmation, the backend resolves the existing \`profiles.id\` (the same UUID as \`auth.users.id\`) and stores the Telegram display name and username.
5. The iOS app polls and receives that Telegram identity. It must display the identity and ask the player to confirm on the iPhone.
6. Only after the player taps Continue does the app call \`complete_request\`. One atomic update consumes the challenge, then the backend issues a normal Supabase session for that existing Auth user.
7. No new player is created and no account is linked by matching email. Existing game progress remains under the same UUID.

## Secrets

Existing secret used by this new function:

- \`BOT_TOKEN\` — the current Telegram bot token already configured in Supabase.

Additional function secrets/configuration required before deployment:

- \`TELEGRAM_BOT_USERNAME\` — public bot username without the leading @.
- \`TELEGRAM_WEBHOOK_SECRET\` — a new random secret (1–256 characters) used as Telegram's webhook \`secret_token\`.

The function also reads Supabase's existing \`SUPABASE_URL\`, \`SUPABASE_SERVICE_ROLE_KEY\`, and \`SUPABASE_ANON_KEY\`. Never place any of these secrets in the iOS app or GitHub source.

Important: the existing \`telegram-auth\` function still reads \`TELEGRAM_BOT_TOKEN\`. This draft deliberately does not change it, so the existing Telegram Mini App login remains untouched. Do not rename or remove that existing secret as part of this PR.

## API contract

Endpoint: \`POST /functions/v1/ios-telegram-link\`

Create:
\`\`\`json
{ "action": "create_request" }
\`\`\`
Returns \`challenge\`, \`bot_url\`, and \`expires_in\`. Open \`bot_url\` in Telegram, then poll using the challenge.

Poll:
\`\`\`json
{ "action": "poll_request", "challenge": "<challenge returned by create_request>" }
\`\`\`

Returns \`{ "status": "pending" }\`, \`{ "status": "expired" }\`, or after bot confirmation:
\`\`\`json
{
  "status": "awaiting_app_confirmation",
  "telegram_user": { "username": "example", "first_name": "Player" }
}
\`\`\`

The iOS app must display that identity and ask the player to tap Continue. Only then call:

\`\`\`json
{ "action": "complete_request", "challenge": "<same challenge>" }
\`\`\`

This returns a one-time \`access_token\`, \`refresh_token\`, \`expires_in\`, and the existing user UUID. The iOS client must pass the session to its Supabase client and must not log or persist the challenge outside the short-lived sign-in flow.

## Webhook safety — do not configure blindly

Telegram permits only one webhook URL per bot. The existing bot may already have a webhook used by another service. Before setting any webhook:

1. Inspect the current configuration with Telegram Bot API \`getWebhookInfo\` using the existing bot token, without printing or sharing the token.
2. If a webhook already exists, do not overwrite it. Integrate this handler into the existing webhook receiver or explicitly plan a coordinated migration.
3. Only if the current webhook is confirmed unused or safely migrated, configure the new function URL with a fresh \`secret_token\` matching \`TELEGRAM_WEBHOOK_SECRET\`.
4. Verify the webhook URL and delivery using a test bot account before enabling iOS login.

This PR does not call \`setWebhook\`, deploy an Edge Function, change Supabase secrets, or touch the current bot configuration.

## Database

The migration creates two private tables:

- \`ios_telegram_link_requests\`: hashed challenge, Telegram sender ID and display identity, existing user UUID, state and expiry/consumption timestamps.
- \`ios_telegram_link_attempts\`: hashed IP and short-window request count.

RLS is enabled and all direct access is revoked from \`anon\` and \`authenticated\`; only the Edge Function's service role can access the tables. The rate-limit RPC is also executable only by \`service_role\`.

## Important implementation boundary

This flow only signs in an existing Telegram game account. It does not merge an Apple/Google account with a different UUID, does not alter \`profiles.tg_id\`, and does not change the Telegram Mini App or Android linking code. A separate account-merge workflow would be required for accounts that already exist under different UUIDs.

## iOS client behavior

The native iOS client detects the Capacitor `ios` platform and shows a dedicated sign-in gate. It calls `create_request`, keeps the challenge in memory, exposes the returned Telegram deep link, polls `poll_request`, displays the confirmed Telegram identity, and calls `complete_request` only after the user taps the final confirmation button on the iPhone. The resulting Supabase session is stored through `sb.auth.setSession`. The Android native platform check is now explicit (`getPlatform() === "android"`) so the iOS app does not accidentally use the Android six-character code screen. The ordinary Telegram Mini App login remains unchanged.

## Manual test plan before release

- Create request; verify only the hash is stored and expiry is five minutes.
- Open deep link as the Telegram account that owns the existing game profile.
- Verify bot Confirm returns the same \`profiles.id\` / Auth UUID and the app shows the correct Telegram identity before the final Continue tap.
- Verify the app does not receive a session until Continue is tapped.
- Verify Cancel, expiry, malformed challenge, unknown Telegram ID, and wrong Telegram sender fail safely.
- Replay the same confirmation and call complete concurrently; at most one call receives a session.
- Verify the existing Mini App login and Android linking still work.
- Verify logs contain no bot token, challenge, magic-link token hash, access token, or refresh token.
