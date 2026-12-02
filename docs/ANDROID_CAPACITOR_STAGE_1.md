# Android / Capacitor — Stage 1

## Goal

Prepare a repeatable Android wrapper build without rewriting the existing game or changing Telegram authentication, Supabase data, or the Scriptable admin panel.

## Current structure

- The game entry point is the repository-root `index.html`.
- The game dynamically imports `web/src/api.js`.
- Supabase public configuration is in the existing `web/config.js`.
- The Android web bundle therefore keeps the same relative layout: `dist/index.html` and `dist/web/**`.

## Build

1. Install Node.js 22 and Java 21.
2. Run `npm install`.
3. Run `npm run build:mobile`.
4. Run `npx cap add android` (once per generated Android project).
5. Run `npx cap sync android`.
6. Run `cd android && ./gradlew assembleDebug`.

GitHub Actions performs these steps on demand and uploads a debug APK artifact.

## Deliberate limitations in Stage 1

- The existing login still requires Telegram `initData`. The Android login flow is a separate next stage; this APK is only a wrapper/build validation and is not yet a playable RuStore release.
- No Supabase migration, production function deployment, player-data update, or authentication change is performed.
- `index.html`, Telegram behavior, and `admin/RayonAdmin.js` are not modified.
- The generated Android project is created in the CI runner for this first build. We will decide whether to commit the native project after verifying the build output.
