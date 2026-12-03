# Google Sign-In setup checklist for iOS

This document is a preparation checklist only. Do not configure production Supabase or commit credentials until the user explicitly approves the configuration stage.

## Identifiers already established

- iOS bundle identifier: `com.rayonzarubl.game`
- Supabase project: use the existing project only after confirming its project URL/ref in the dashboard; never guess it.
- Native flow: obtain a Google ID token on iOS, then exchange it with Supabase Auth using `signInWithIdToken({ provider: 'google', token, nonce? })`.
- For linking Google to an existing Telegram-authenticated player, use Supabase identity linking while the existing session is active, then verify the same Supabase Auth UUID remains in use.

## Google Cloud Console prerequisites

1. Create or select a Google Cloud project dedicated to this app.
2. Configure the OAuth consent screen / Google Auth Platform branding and audience. Provide the app name, support email, developer contact email, and privacy-policy / terms URLs when required.
3. Create an OAuth client ID for **iOS** and set its bundle ID to exactly `com.rayonzarubl.game`.
4. Create an OAuth client ID for **Web application**. Supabase's Google provider configuration requires the web client ID and its client secret; keep the secret private.
5. Keep the iOS client ID and web client ID distinct and record them securely. The iOS app uses the iOS client ID; Supabase provider settings accept both client IDs (comma-separated) and the web client secret.
6. If Google requires additional app verification or test-user configuration for the consent-screen audience, complete that before device testing.

Google console UI labels can change. Follow the current Google Sign-In for iOS guide and current Supabase Google provider guide rather than relying on screenshots.

## Supabase configuration — not yet performed

In the Supabase Dashboard, Authentication → Providers → Google:
- Enable Google only when the Google Cloud credentials are ready.
- Add the Web client ID and iOS client ID to Client IDs, comma-separated.
- Add the Web client secret in the secret field.
- Supabase's current Google guide calls out enabling **Skip nonce check** for its documented iOS native integration. Before changing this security setting, confirm the exact native plugin/token flow and whether it can pass and validate nonce correctly. Prefer nonce validation whenever the chosen native library supports it; do not casually disable nonce validation.
- Save only after reviewing the exact project and environment (staging first; production only with separate explicit approval).

Never paste client secrets, private keys, Supabase service-role keys, or live user tokens into chat, GitHub source, screenshots, or commits. The public OAuth client IDs are identifiers, but still keep a record of which environment they belong to.

## Native implementation requirements

- Select and pin a maintained Capacitor-compatible Google Sign-In plugin/library after verifying current Capacitor 8 compatibility and iOS support.
- Configure the iOS URL scheme / reversed client ID exactly as required by the chosen Google iOS SDK/plugin.
- Obtain the Google ID token from the native SDK and send it to Supabase Auth.
- For existing players, call identity linking while the Telegram-created Supabase session is active; do not call sign-in as a substitute for linking.
- Handle cancellation, missing ID token, invalid/expired token, provider identity already linked to another user, and offline/network failures.
- Do not change the Telegram Mini App login path, Telegram iOS pairing Edge Function, Android auth, game tables, or game RPCs as part of this Google-only preparation.

## Official references

- Supabase Google provider setup and native iOS flow: https://supabase.com/docs/guides/auth/social-sign-in/auth-google
- Supabase JavaScript ID-token sign-in: https://supabase.com/docs/reference/javascript/auth-signinwithidtoken
- Supabase identity linking: https://supabase.com/docs/guides/auth/auth-identity-linking
- Google Sign-In for iOS: https://developers.google.com/identity/sign-in/ios/start-integrating
