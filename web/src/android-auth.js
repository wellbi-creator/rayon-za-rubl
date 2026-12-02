// Client helpers for linking the existing Telegram player account to Android.
// This module never creates a player profile or changes the player's UUID.

import { sb } from "./api.js";
import { SUPABASE_URL, SUPABASE_ANON_KEY } from "../config.js";

async function request(action, payload, accessToken = SUPABASE_ANON_KEY) {
  const response = await fetch(`${SUPABASE_URL}/functions/v1/android-auth`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${accessToken}`,
    },
    body: JSON.stringify({ action, ...payload }),
  });

  const result = await response.json().catch(() => ({}));
  if (!response.ok) {
    const error = new Error(result.error || "android_auth_failed");
    error.code = result.error || "android_auth_failed";
    throw error;
  }
  return result;
}

/** Call from an already authenticated Telegram game session. */
export async function createAndroidLinkCode() {
  const { data, error } = await sb.auth.getSession();
  if (error) throw error;
  const accessToken = data.session?.access_token;
  if (!accessToken) throw new Error("telegram_session_required");
  return request("create_code", {}, accessToken);
}

/** Call from the Android app to sign in to the linked Telegram player account. */
export async function loginWithAndroidCode(code) {
  const result = await request("redeem_code", { code });
  if (!result.access_token || !result.refresh_token) {
    throw new Error("android_session_missing");
  }

  const { error } = await sb.auth.setSession({
    access_token: result.access_token,
    refresh_token: result.refresh_token,
  });
  if (error) throw error;
  return result.user;
}
