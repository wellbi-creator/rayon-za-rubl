# iOS App Architecture — preparation only

**Status:** planning/audit document. No production code, Supabase schema, Edge Functions, bot settings, or Telegram Mini App were changed.

**Target:** a standalone iPhone app for “Район за рубль”, installed from its own App Store icon and usable without opening Telegram. The existing Telegram Mini App remains a separate working client.

## 1. Current repository and backend audit

Read-only inspection on 2026-12-03 found:

- The game client is an HTML/JavaScript app: repository-root `index.html`, `web/src/api.js`, `web/config.js`.
- The default `main` branch already contains a Capacitor Android shell: `capacitor.config.json`, `@capacitor/core@8.6.0`, `@capacitor/android@8.6.0`, a mobile build script, and Android CI workflows.
- There is currently no committed `ios/` native project and `@capacitor/ios` is not yet a dependency.
- The current game bundle is shared by the Telegram web client and the Android wrapper. iOS must be added as a separate native target and must not require Telegram WebApp APIs at startup.
- Supabase project currently uses region `eu-central-1` (Frankfurt). This is recorded as infrastructure context only; no data was read or moved.
- The canonical player key is the Supabase Auth UUID: `public.profiles.id` references `auth.users.id`, and the game-state tables reference the same Auth UUID. `profiles.tg_id` is a unique Telegram identifier.
- The production `telegram-auth` Edge Function is active (version 6); `android-auth` is active (version 3).
- A read-only provider aggregate of `auth.identities` showed only `email` identities at the time of inspection. This does **not** prove whether Apple/Google providers are configured in the Supabase dashboard; that setting still needs a separate review.
- The deployed production `telegram-auth` source currently creates legacy emails in the `tg<ID>@telegram.local` format. The repository `main` source creates `telegram_<ID>@users.telegram.local`. The current Android auth implementation accepts both formats. Reconcile this source/deployment difference before changing or redeploying authentication.
- Existing Android account linking is the reverse direction from the requested iOS flow: a signed-in Telegram Mini App creates a short-lived one-time code, then Android redeems it for the same Supabase user. It stores a hash, expires codes, consumes them atomically, and rate-limits redemption. Keep this existing flow unchanged while designing iOS.

### Branch note

The iOS preparation branch is based on `main`, because that branch contains the existing Capacitor Android shell and Android authentication implementation. The older `rustore-android` branch inspected during the audit does not contain those same Capacitor/iOS preparation files. This PR is documentation-only and is not merged.

## 2. Recommended iOS technology

Use **Capacitor iOS 8.6.0** alongside the existing Capacitor 8.6.0 core/Android packages, rather than rewriting the whole game in SwiftUI immediately.

This produces a real installable iOS application with:
- its own iOS bundle identifier, icon, launch screen, and App Store listing;
- a native iOS container using WKWebView for the existing game client;
- native iOS authentication flows and deep links;
- a separate iOS build target and release pipeline.

This is a hybrid native app, not a full SwiftUI rewrite. The game UI and gameplay remain in the existing web client unless a later task deliberately replaces specific screens with native SwiftUI.

Capacitor 8 documentation: https://capacitorjs.com/docs/v8/ios
Capacitor 8 environment requirements: https://capacitorjs.com/docs/v8/getting-started/environment-setup

Capacitor 8 supports iOS 15+ and requires macOS/Xcode 26+ for local iOS builds. If no Mac is available, a macOS CI runner can build the project, but physical-device testing is still needed.

## 3. iOS login screen

Show three independent sign-in options:

1. **Continue with Apple** — native Sign in with Apple.
2. **Continue with Google** — native Google Sign-In.
3. **Continue with Telegram** — open the Telegram bot and require an explicit confirmation there.

Telegram is optional for the standalone app. The iOS app must be launchable and usable without Telegram installed; Telegram linking is only one authentication option.

### Apple and Google

- Use native provider SDKs to obtain provider ID tokens.
- Exchange verified ID tokens with Supabase Auth using its native token sign-in API.
- When a user is already signed in to the canonical game account, use Supabase identity linking to attach Apple/Google to that same user.
- Enable and test Supabase manual identity linking before exposing account linking in the UI.
- Do not use email equality as the account-linking proof. Existing Telegram accounts use synthetic internal email addresses, so Apple/Google email matching is not a safe mapping mechanism.
- Store no provider client secrets or Supabase service-role key in the iOS app.

Supabase references:
- Swift native ID-token sign-in: https://supabase.com/docs/reference/swift/auth-signinwithidtoken
- Swift OAuth: https://supabase.com/docs/reference/swift/auth-signinwithoauth
- Identity linking: https://supabase.com/docs/guides/auth/auth-identity-linking

### Telegram confirmation flow for iOS

The requested flow is not implemented by the current `telegram-auth` function. That function validates Telegram Mini App `initData`; it does not receive bot messages or callback-button updates.

A separate server-side pairing flow is required:

1. iOS calls a new unauthenticated-start endpoint to create a high-entropy pending link request. The server stores only a hash of the secret challenge, a short expiry, attempt counters, creation time, and state.
2. The app opens a Telegram deep link to the existing bot. The start payload contains only an opaque, short-lived, one-time challenge — never a Supabase access token, refresh token, service key, or Telegram user ID supplied by the app.
3. The bot displays which app is requesting access and asks the Telegram user to confirm or cancel.
4. A server-side Telegram bot webhook receives the callback. It validates Telegram's webhook secret token, obtains the Telegram user ID from the authenticated Telegram update, and checks that the challenge is valid and unexpired.
5. On explicit confirmation, the backend atomically consumes the challenge, resolves the existing Telegram profile by its verified `tg_id`, and issues a Supabase session for that exact existing `auth.users.id`.
6. iOS stores the returned session using the Supabase client. The player lands in the existing Telegram game profile and keeps the existing progress.

Security requirements:
- Use cryptographically random challenges; store only their hashes.
- Short expiry (recommended 3–5 minutes), one-time atomic consumption, rate limits, and generic failure messages.
- Bind confirmation to the Telegram user ID extracted from an authenticated Telegram webhook request (validate the configured secret-token header), not from app input.
- Require the user to tap an explicit confirmation button in the bot.
- Never send session tokens through Telegram messages, bot deep-link parameters, analytics, or logs.
- Do not expose service-role credentials to the app or bot client.
- Verify webhook authenticity and make callback handling idempotent.
- Check the existing bot's webhook configuration and ownership before calling Telegram `setWebhook`: setting a webhook can replace an existing webhook. No webhook was inspected or changed during this audit.

Existing Telegram Mini App `telegram-auth` and existing Android linking must remain operational and unchanged.

## 4. One canonical player account — no silent duplicates

The invariant is **one game profile = one canonical Supabase Auth UUID**. Apple, Google, and Telegram are authentication identities for that profile, not separate game profiles.

- Existing Telegram players keep their current `auth.users.id`, `profiles.id`, `profiles.tg_id`, balances, houses, cars, achievements, and all other progress.
- When an existing Telegram player confirms Telegram on iOS, issue a session for that existing UUID. Do not create another Auth user.
- After that session is active, Apple and Google can be linked to the same user through the supported identity-linking flow.
- A brand-new Apple/Google player may receive a new canonical UUID and a new game profile.
- If an Apple/Google account and an existing Telegram profile already belong to two different UUIDs, **do not silently merge them, overwrite `profiles.tg_id`, or move game rows automatically**. This conflict needs an explicit, transaction-safe account-recovery/merge design covering every player table, unique key, transaction ledger, and admin/audit relation. Until that is designed and tested, show a clear recovery path.
- Do not allow unlinking the last usable sign-in method. Require recent reauthentication before changing linked identities.

Recommended onboarding hint: players who already have progress in Telegram should choose “Continue with Telegram” first, then attach Apple and/or Google in profile settings.

## 5. Profile settings

Add a “Sign-in methods” section after authentication:

- Apple — connected / connect
- Google — connected / connect
- Telegram — connected / connect
- Show the connected provider identity without exposing private tokens.
- Confirm before unlinking; prevent removal of the final sign-in method.
- Add an in-app account deletion flow and server-side deletion workflow before App Store submission.

## 6. App Store review and product requirements

A Capacitor wrapper is a technical starting point, not a guarantee of App Store approval.

Apple's current guidelines require apps to offer substantial app-like functionality rather than merely repackaging a website (Guideline 4.2). Because this game has public profiles and user-supplied profile content, moderation/report/block controls and a reachable support contact must be reviewed before submission (Guideline 1.2). If Apple treats any hosted HTML5 game content as software under Guideline 4.7, the additional 4.7 requirements must also be assessed. Google sign-in must be accompanied by an equivalent privacy-preserving login option; the planned Apple sign-in covers this requirement (Guideline 4.8).

Also required before submission:
- privacy policy link in App Store Connect and inside the app;
- account deletion inside the app;
- age rating and accurate store metadata;
- working demo account or demo mode and review notes;
- stable backend during review;
- App Store-compliant purchase handling if paid digital goods or currency are ever introduced;
- test on real iPhones, not only simulator.

Official Apple guidelines: https://developer.apple.com/app-store/review/guidelines/

## 7. Implementation phases

### Phase 0 — read-only audit (completed)
- Inspect current Capacitor shell, Supabase Auth structure, Telegram auth, and Android linking.
- Record production/repository source mismatch.
- No production writes.

### Phase 1 — finalize auth contract
- Confirm the existing bot and webhook owner.
- Confirm Apple Developer account holder and bundle identifier.
- Configure Apple and Google provider credentials in a staging environment.
- Define conflict behavior for an Apple/Google identity already linked to a different UUID.
- Reconcile deployed `telegram-auth` source with the repository before any auth deployment.

### Phase 2 — staging backend only
- Design a dedicated iOS Telegram pairing-request table and Edge Function(s).
- Add webhook verification, challenge hashing, expiry, atomic consumption, rate limits, audit events, and tests.
- Test against a staging Supabase project and a test Telegram bot.
- Do not change production tables or deploy to the live bot until separately approved.

### Phase 3 — isolated iOS shell
- Add `@capacitor/ios@8.6.0` and generate the iOS project on a dedicated branch.
- Add iOS app icon, launch screen, bundle configuration, URL schemes/universal links, and safe-area handling.
- Add native Apple and Google sign-in.
- Add Telegram bot-confirmation entry point.
- Keep the Telegram Mini App login path unchanged.

### Phase 4 — QA and TestFlight
- Verify new Apple/Google accounts.
- Verify Telegram confirmation returns the existing UUID.
- Verify linked identities sign in to the same profile.
- Test expired, reused, guessed, cancelled, and cross-user challenges.
- Test logout, token refresh, account deletion, reinstall, offline behavior, iPhone sizes, and game progress.
- Test conflict cases without moving production player data.
- Build and distribute through TestFlight.

### Phase 5 — App Store submission
- Complete Apple review checklist, privacy disclosures, demo account, screenshots, age rating, and review notes.
- Submit only after the account, legal, privacy, and moderation requirements are satisfied.

## 8. Explicit non-goals of this preparation

This document does not authorize or perform:
- production SQL migrations or table changes;
- production Edge Function deployment;
- Telegram bot webhook changes;
- account merging or player-data movement;
- changing the current Telegram Mini App;
- changing or rebuilding the stable Android release;
- App Store account enrollment, certificate creation, or signing;
- merging this documentation PR.

All implementation steps that touch production or the existing game require a separate review and explicit approval.
