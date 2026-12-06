# Telegram confirmation for the standalone iOS app

**Status (2026-12-03):** the production Supabase migration and `ios-telegram-link` Edge Function are deployed. Telegram's webhook is registered and verified with `getWebhookInfo`. Telegram-originated POST requests reached the function and received HTTP 200. The iOS client sign-in screen is implemented on branch `ios-telegram-bot-link-2026-12`; it is not merged or released. The iOS Simulator build and real-device flow still need verification.

## Sign-in flow

1. The iOS app calls `create_request`. The function creates a cryptographically random, five-minute challenge and stores only its SHA-256 hash.
2. The app opens the returned Telegram deep link.
3. The bot accepts the start command only in a private chat and only if the Telegram ID already has a row in `public.profiles`.
4. The bot displays explicit Confirm / Cancel buttons. The callback sender must match the Telegram ID that opened the challenge.
5. On confirmation, the backend resolves the existing `profiles.id` (the same UUID as `auth.users.id`) and stores the Telegram display name and username.
6. The iOS app polls the request and displays the confirmed Telegram identity.
7. Only after the player taps Continue on the iPhone does the app call `complete_request`. The backend atomically consumes the challenge and issues a Supabase session for that existing Auth user.
8. No new player is created and no account is linked by matching email. Existing game progress remains under the same UUID.

## Production configuration

The new function reads the existing `BOT_TOKEN` secret. The public bot username defaults to `rayon_zarubl_bot`; `TELEGRAM_BOT_USERNAME` may override it. The `TELEGRAM_WEBHOOK_SECRET` secret is configured in Supabase and must match Telegram's webhook secret token. Supabase provides `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, and `SUPABASE_ANON_KEY` to the Edge Function runtime.

Never put bot tokens, webhook secrets, service-role keys, access tokens, or refresh tokens in the iOS app or GitHub source. The existing `telegram-auth` function still reads `TELEGRAM_BOT_TOKEN`; it was not changed. Do not rename or remove that secret.

## Webhook status

Before setup, `getWebhookInfo` returned an empty URL. The new function URL was then registered using Telegram `setWebhook`; Telegram returned `ok: true` and `Webhook was set`. A follow-up `getWebhookInfo` confirmed the URL and allowed updates `message` and `callback_query`. Supabase logs later showed Telegram-originated POST requests returning HTTP 200.

Telegram permits only one webhook per bot. Do not call `setWebhook` again unless the endpoint or secret is intentionally rotated. An ordinary `/start` message does not begin this flow by design; the bot expects a one-time deep link containing `ios_<challenge>`, created by the iOS app.

## API contract

Endpoint: `POST /functions/v1/ios-telegram-link`

Create:
```json
{ "action": "create_request" }
```

Returns `challenge`, `bot_url`, and `expires_in`.

Poll:
```json
{ "action": "poll_request", "challenge": "<challenge>" }
```

Returns `pending`, `expired`, or, after bot confirmation, `awaiting_app_confirmation` with the Telegram username and first name.

Complete only after the user confirms the displayed identity on the iPhone:
```json
{ "action": "complete_request", "challenge": "<same challenge>" }
```

The function returns a one-time access token and refresh token for the existing user. The client stores them through `sb.auth.setSession`. The challenge is kept in memory only and is not written to local storage.

## Database and security

The migration creates two private tables:

- `ios_telegram_link_requests`: hashed challenge, Telegram sender ID and display identity, existing user UUID, state and expiry/consumption timestamps.
- `ios_telegram_link_attempts`: hashed IP and short-window request count.

RLS is enabled and direct access is revoked from `anon` and `authenticated`; only the Edge Function's service role can access the tables. The rate-limit RPC is executable only by `service_role`. The webhook validates Telegram's `x-telegram-bot-api-secret-token` header before processing updates.

The flow does not merge separate Apple/Google UUIDs, does not alter `profiles.tg_id`, and does not change Telegram Mini App login or Android account linking. Apple and Google native sign-in are separate future work.

## iOS client implementation

The native iOS client detects the Capacitor `ios` platform and shows a dedicated sign-in gate. It calls `create_request`, exposes the Telegram deep link, polls `poll_request`, displays the confirmed Telegram identity, and calls `complete_request` only after the user taps the final confirmation button on the iPhone. The resulting Supabase session is stored through `sb.auth.setSession`.

Native platform detection now distinguishes `ios` from `android`, so iOS does not accidentally use the Android six-character code screen. The ordinary Telegram Mini App login and Android login code flow are left unchanged.

A GitHub Actions workflow builds an unsigned iOS Simulator app on a macOS runner. This artifact is for simulator verification only; it is not an installable iPhone IPA and does not include App Store signing.

A separate `.github/workflows/ios-device.yml` workflow now compiles the app for the physical iPhone target (`iphoneos`) with code signing disabled. Its `App.app` artifact verifies device-architecture compilation, but **cannot be installed on a real iPhone**. The simulator workflow remains separate.

### What is still required for a real iPhone install / TestFlight

A signed IPA requires an Apple Developer Program team and signing assets. Configure these as GitHub Actions secrets only (never commit them to the repository):

- `IOS_CERTIFICATE_BASE64`: base64-encoded Apple Distribution certificate exported as a password-protected `.p12`.
- `IOS_CERTIFICATE_PASSWORD`: password for that `.p12`.
- `IOS_PROVISIONING_PROFILE_BASE64`: base64-encoded App Store provisioning profile for bundle ID `com.rayonzarubl.game`.
- `IOS_TEAM_ID`: Apple Developer Team ID.

The signed IPA / TestFlight workflow is not enabled until those assets exist and the Apple Developer team has the app identifier and profile configured. Do not send certificate files, passwords, private keys, or provisioning profiles in chat.


## Manual test plan before release

- Run GitHub CI and the iOS Simulator build.
- Create a request from the iOS app and open its deep link using the Telegram account that owns the existing game profile.
- Verify bot Confirm returns the same `profiles.id` / Auth UUID and the app shows the correct Telegram identity before the final Continue tap.
- Verify the app does not receive a session until Continue is tapped.
- Verify Cancel, expiry, malformed challenge, unknown Telegram ID, and wrong Telegram sender fail safely.
- Replay the same confirmation and call complete concurrently; at most one call receives a session.
- Verify the existing Mini App login and Android linking still work.
- Test the deep-link handoff and return behavior on a physical iPhone.
- Verify logs contain no bot token, challenge, magic-link token hash, access token, or refresh token.
