# iOS Apple and Google Authentication — Phase 1

**Status:** isolated implementation branch; preparation only. No production code, Supabase settings, database schema, Edge Functions, Telegram bot/webhook, Android release, or player data were changed.

## Base

This branch starts from the tested iOS Telegram sign-in commit:
`2b365f5b338e8d71050964dbe5b4e389f60fd7ee`.

The existing Telegram login was manually verified on a real iPhone and must remain unchanged.

## Current client findings

- The game client is a shared HTML/JavaScript client loaded by the Capacitor iOS and Android shells and Telegram Mini App.
- `web/src/api.js` creates the shared Supabase JS client with persistent sessions and automatic token refresh.
- The web login path uses Telegram Mini App `initData` and the `telegram-auth` Edge Function.
- The tested iOS path uses the separate `ios-telegram-link` Edge Function and sets the resulting Supabase session on that same client.
- Native iOS detection and the Telegram login gate live in the existing client entry HTML. Changes there can affect the working iOS and Android paths, so provider UI must be added behind platform-specific checks and must not replace either existing flow.
- `@capacitor/ios`, `@capacitor/android`, and `@capacitor/core` are all pinned to 8.6.0 in this branch.

## Account invariant

One game profile remains one canonical Supabase Auth UUID. Apple, Google, and Telegram are sign-in identities attached to that UUID, not separate game profiles.

For an existing player:
1. Sign in through the already-working Telegram method first.
2. While that existing Supabase session is active, explicitly link Apple or Google identity to the current user.
3. Verify the provider identity is attached to the same Auth UUID before showing it as connected.

Do not:
- match or merge accounts merely because email addresses are equal;
- create a new profile during a link operation;
- silently move game rows or overwrite Telegram IDs if a provider is already linked to another UUID;
- unlink the last available sign-in method;
- put provider client secrets, Supabase service-role credentials, access tokens, or refresh tokens in the app source or logs.

A provider identity already attached to a different UUID must produce a clear conflict/recovery message. Automated account merging is out of scope.

## Phase 1 scope

- Keep the existing Telegram sign-in UI and APIs intact.
- Add a separate, platform-gated provider-auth adapter only after native Apple/Google token acquisition is selected and verified.
- Use Supabase Auth native ID-token sign-in for a new Apple/Google account, and Supabase identity linking for an already authenticated existing account.
- Add a profile “Sign-in methods” view only after provider linking and unlinking behavior is fully testable.
- Require recent reauthentication for sensitive identity changes and prevent unlinking the final provider.
- Test provider cancellation, invalid/expired tokens, already-linked identities, duplicate-account conflicts, logout, token refresh, reinstall, and offline behavior.

## Required configuration before functional provider login

These are prerequisites, not completed actions:
- Apple Developer Program membership and Sign in with Apple capability for the app identifier.
- Supabase Apple provider configuration and matching Apple identifiers/keys.
- Google Cloud OAuth client configuration for iOS, including the correct bundle identifier and URL scheme.
- Supabase Google provider configuration.
- Selection and version pinning of maintained Capacitor-compatible native Apple and Google sign-in plugins.
- A staging Supabase project and test provider accounts for end-to-end testing.

Do not deploy provider configuration or change production auth settings as part of this phase.

## Important pre-existing auth audit note

The previous read-only audit documented a difference between the deployed production `telegram-auth` Edge Function and the repository's `main` source regarding legacy Telegram synthetic email formats. Reconcile this only in a separately reviewed task before any auth-function redeployment. This work must not redeploy or modify `telegram-auth`.

## Safety boundary

This phase is deliberately isolated from the working game. No changes are made to game RPCs, profile/game tables, Telegram Mini App login, the iOS Telegram pairing backend, Android authentication, production Supabase, or the live Telegram bot. Keep this branch as a draft until device tests pass and the user explicitly approves the next step.
