# Android / RuStore — Release preparation

## What is prepared

- The Android app uses the same root `index.html` and `web/**` assets as the Telegram Mini App.
- The package identifier is `com.rayonzarubl.game`; keep it unchanged after the first public release.
- The Android client signs into the existing Supabase player account using the one-time Telegram pairing code. It does not create a second player identity.
- Supabase Auth is configured with `persistSession: true` and automatic token refresh. Game progress is loaded from the server after authentication, so Telegram and Android use the same player UUID and server-side state.
- The new manual workflow builds a Release APK and Android App Bundle (AAB). It does not deploy database migrations or Edge Functions.

## Build a release candidate

GitHub → Actions → **Android RuStore release candidate** → Run workflow.

Choose:
- Version name, initially `1.0.0`
- Version code, initially `1`; increase it for every subsequent store upload

If no signing secrets are configured, the workflow uploads an **unsigned** APK and AAB for build validation only. Unsigned files cannot be published to RuStore or installed as a normal release.

## Enable signed releases

Create a dedicated Android upload/release keystore and store its values only in GitHub repository Actions secrets:

- `ANDROID_KEYSTORE_BASE64` — Base64 of the keystore file
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

The workflow signs the APK and AAB only when all four secrets are present. If some but not all are present, the build fails instead of silently producing a misleading package.

**Keep a secure offline backup of the keystore and passwords.** Losing the signing key can prevent updates to the published app. Never commit the keystore, passwords, or generated signing files to the repository.

Example for converting an existing keystore to Base64 on a trusted computer:
```bash
base64 -w 0 release.keystore
```
On macOS:
```bash
base64 < release.keystore | tr -d '\\n'
```

## Manual device checks before store submission

1. Sign in on Android with a fresh one-time code from the Telegram profile.
2. Confirm the Android profile shows the same nickname and profile details.
3. Compare balance, houses, repairs, cars, collections, achievements, and reputation in Telegram and Android.
4. Change one harmless profile field or claim a small in-game reward on Android; reopen Telegram and confirm the same server state is shown.
5. Force-stop Android, reopen it, and confirm the saved session restores without asking for another pairing code.
6. Sign out only if a sign-out feature is intentionally added; never test by resetting the player's game.

These checks require the owner's live account and physical device. CI can compile the package but cannot prove a particular player's data parity without that authenticated test.

## RuStore listing items still needed

- Final app icon and store screenshots
- Public privacy-policy URL and support contact
- Store description, category, age rating, and content declarations
- Signed AAB/APK and final review of permissions and SDK declarations
- RuStore developer account and application listing

Do not submit an unsigned artifact. The app has not been submitted to RuStore by this workflow.
