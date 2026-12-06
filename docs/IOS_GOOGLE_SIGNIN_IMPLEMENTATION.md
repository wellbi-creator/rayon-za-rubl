# Google Sign-In iOS — implementation notes

## Current baseline

- Base branch: `ios-telegram-bot-link-2026-12` (tested Telegram iOS login).
- Capacitor: 8.6.0.
- Bundle ID: `com.rayonzarubl.game`.
- Supabase JS client: shared `sb` in `web/src/api.js`.
- Existing iOS Telegram flow: `iosTelegramAuth`; keep it unchanged.
- Google OAuth provider has been configured by the project owner in Supabase.

## OAuth client identifiers

The public iOS OAuth Client ID:

`340708814347-j29gquqjsgu1jah4ksmekdgbpm8ahj55.apps.googleusercontent.com`

Reversed iOS URL scheme:

`com.googleusercontent.apps.340708814347-j29gquqjsgu1jah4ksmekdgbpm8ahj55`

The Web Client ID and Web Client Secret are intentionally not stored in this repository. Never commit the Web Client Secret.

## Native implementation

Use `@capgo/capacitor-social-login` v8 (the major version matching Capacitor 8).

The plugin is initialized lazily by `getNativeGoogleTokens()` in `web/src/api.js`. Native Google authentication returns an ID token (and access token when supplied by the plugin).

Two separate Supabase operations are exposed:

- `signInWithGoogle()`: calls `sb.auth.signInWithIdToken({ provider: "google", token, access_token })`. First-time Google users get a new Supabase auth user; returning users get the existing Google identity's account.
- `linkGoogleToCurrentAccount()`: requires an existing authenticated session, calls `sb.auth.linkIdentity()` with the native Google ID token, then verifies that the Supabase user UUID did not change.

The iOS sign-in gate offers both Telegram and Google. Google is available for both registration and returning sign-in. Account linking remains available under Settings for an already authenticated player.

## Account safety

- Never copy, merge, or move game data between Supabase user UUIDs.
- If Google is already owned by another account, the link operation must fail and show the Supabase error; the current account remains unchanged.
- Keep the Telegram login function, `iosTelegramAuth`, `ios-telegram-link`, Telegram auth Edge Functions, and production database unchanged.
- A successful Google sign-in continues through the normal `game_bootstrap` flow; server-side game state remains keyed by the Supabase user UUID.
- Do not put service-role keys, Web Client Secrets, access tokens, refresh tokens, or private credentials in the repository.

## iOS callback configuration

The build workflow runs `scripts/configure-ios-google.py` after Capacitor generates the iOS project. The script adds the reversed Google URL scheme to `CFBundleURLTypes` without replacing existing schemes. Keep Capacitor's SceneDelegate URL forwarding intact.

## Validation checklist

1. Build the mobile bundle and unsigned iOS device app in GitHub Actions.
2. On a clean install, choose Google and verify the account chooser appears.
3. Complete first-time Google registration and verify a new game profile is provisioned by `game_bootstrap`.
4. Sign out/reinstall or clear the local session, choose the same Google account, and verify the same Supabase UUID and game progress return.
5. Sign in through Telegram, link a Google identity in Settings, then sign out and verify Google signs in to the same Supabase UUID.
6. Attempt to link a Google identity already owned by a different Supabase user; verify the operation is rejected and neither account's game data changes.
7. Regression-test Telegram login and the existing Android login path.

No production rollout should happen until the iOS build and account-flow checks pass.
