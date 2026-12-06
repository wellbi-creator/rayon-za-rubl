# Google Sign-In iOS — implementation notes

## Current baseline

- Base branch: `ios-telegram-bot-link-2026-12` (tested Telegram iOS login).
- Capacitor: 8.6.0.
- Bundle ID: `com.rayonzarubl.game`.
- Supabase JS client: shared `sb` in `web/src/api.js`.
- Existing iOS Telegram flow: `iosTelegramAuth`; do not change it.
- Google OAuth provider has been configured by the project owner in Supabase.

## OAuth client identifiers

The owner supplied the public iOS OAuth Client ID:

`340708814347-j29gquqjsgu1jah4ksmekdgbpm8ahj55.apps.googleusercontent.com`

Reversed iOS URL scheme:

`com.googleusercontent.apps.340708814347-j29gquqjsgu1jah4ksmekdgbpm8ahj55`

The Web Client ID and Web Client Secret are intentionally not stored in this repository. Never commit the Web Client Secret.

## Planned native integration

Use `@capgo/capacitor-social-login` v8 (the major version matching Capacitor 8). Do not use v9, which targets Capacitor 9.

iOS provider initialization:

```js
await SocialLogin.initialize({
  google: {
    iOSClientId: "340708814347-j29gquqjsgu1jah4ksmekdgbpm8ahj55.apps.googleusercontent.com",
    mode: "online",
  },
});
```

Add the reversed URL scheme to the existing `CFBundleURLTypes` array in `ios/App/App/Info.plist`; preserve all existing URL schemes. Capacitor 8.5+ uses the UIScene URL forwarding path. Keep Capacitor's SceneDelegate forwarding intact. The plugin documents automatic handling through Capacitor's `capacitorOpenURL` notification.

## Account-linking requirements

- Google login must be offered as **link Google to the currently authenticated account**, not as a second independent sign-up path.
- Require an active Supabase session first (normally obtained through the existing Telegram flow).
- Obtain the native Google ID token, then call Supabase identity linking for the current user using the supported `linkIdentity` flow / native ID-token exchange as appropriate to the installed Supabase JS version.
- Never auto-merge accounts by email.
- If the Google identity belongs to another Supabase UUID, show a conflict and stop; do not move game data.
- Do not change `login()`, `iosTelegramAuth`, `ios-telegram-link`, Telegram auth Edge Functions, or production Supabase settings in this phase.
- Do not add a Google sign-in button until token linking and error handling are implemented and tested.

## Next implementation steps

1. Confirm the iOS native project files and SceneDelegate/AppDelegate lifecycle in the actual branch.
2. Add the v8 plugin dependency and configure only Google provider support.
3. Add the reversed URL scheme without replacing existing URL types.
4. Implement a separate `linkGoogleToCurrentAccount()` method; keep Telegram auth exports byte-for-byte unchanged.
5. Add a UI action only for an already authenticated player.
6. Build the iOS artifact and test both Google linking and Telegram login regression.
7. Review the diff before any merge or production rollout.

## Safety

No service-role key, Web Client Secret, access token, refresh token, or private credential belongs in this repository.
