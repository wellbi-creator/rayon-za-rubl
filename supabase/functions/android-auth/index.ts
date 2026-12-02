// Securely links the existing Telegram player account to the Android app.
// Actions:
//   create_code — requires the player's current Supabase access token.
//   redeem_code — exchanges a short-lived, one-time code for that same user's session.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const CODE_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";
const CODE_LENGTH = 6;
const CODE_TTL_SECONDS = 10 * 60;

function response(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

function isTelegramAccount(email: string | null | undefined): email is string {
  // Production Telegram accounts were originally created with the legacy
  // tg<ID>@telegram.local address. Accept that format as well as the newer
  // telegram_<ID>@users.telegram.local format without changing any accounts.
  return typeof email === "string" && (
    /^tg[0-9]+@telegram\.local$/i.test(email) ||
    /^telegram_[0-9]+@users\.telegram\.local$/i.test(email)
  );
}

function bearerToken(req: Request): string | null {
  const value = req.headers.get("Authorization") ?? "";
  const match = value.match(/^Bearer\s+(.+)$/i);
  return match?.[1] ?? null;
}

function makeCode(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(CODE_LENGTH));
  return Array.from(bytes, (byte) => CODE_ALPHABET[byte & 31]).join("");
}

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function createSessionForUser(userId: string) {
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!supabaseUrl || !serviceRoleKey || !anonKey) return null;

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const publicClient = createClient(supabaseUrl, anonKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: userData, error: userError } = await admin.auth.admin.getUserById(userId);
  const email = userData.user?.email;
  if (userError || !userData.user || !isTelegramAccount(email)) {
    console.error("android-auth account lookup failed:", userError?.message ?? "not a Telegram account");
    return null;
  }

  const { data: link, error: linkError } = await admin.auth.admin.generateLink({
    type: "magiclink",
    email,
  });
  const tokenHash = link?.properties?.hashed_token;
  if (linkError || !tokenHash) {
    console.error("android-auth generateLink failed:", linkError?.message ?? "missing token hash");
    return null;
  }

  const { data: sessionData, error: verifyError } = await publicClient.auth.verifyOtp({
    type: "magiclink",
    token_hash: tokenHash,
  });
  if (verifyError || !sessionData.session) {
    console.error("android-auth verifyOtp failed:", verifyError?.message ?? "session missing");
    return null;
  }

  return {
    access_token: sessionData.session.access_token,
    refresh_token: sessionData.session.refresh_token,
    expires_in: sessionData.session.expires_in,
    user: { id: userId },
  };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return response({ error: "method_not_allowed" }, 405);

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    if (!supabaseUrl || !serviceRoleKey || !anonKey) {
      console.error("android-auth: missing required Supabase secrets");
      return response({ error: "server_not_configured" }, 500);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const publicClient = createClient(supabaseUrl, anonKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    const body = await req.json();
    if (body?.action === "create_code") {
      const token = bearerToken(req);
      if (!token) return response({ error: "not_authenticated" }, 401);

      const { data: authData, error: authError } = await publicClient.auth.getUser(token);
      const user = authData.user;
      if (authError || !user || !isTelegramAccount(user.email)) {
        return response({ error: "telegram_account_required" }, 401);
      }

      // Invalidate any previous code before creating the next one.
      const { error: invalidateError } = await admin
        .from("android_link_codes")
        .update({ used_at: new Date().toISOString() })
        .eq("user_id", user.id)
        .is("used_at", null);
      if (invalidateError) {
        console.error("android-auth invalidate code failed:", invalidateError.message);
        return response({ error: "code_create_failed" }, 500);
      }

      // Remove old records so the table does not grow indefinitely.
      await admin.from("android_link_codes").delete()
        .lt("expires_at", new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString());

      for (let attempt = 0; attempt < 3; attempt++) {
        const code = makeCode();
        const codeHash = await sha256Hex(code);
        const expiresAt = new Date(Date.now() + CODE_TTL_SECONDS * 1000).toISOString();
        const { error: insertError } = await admin.from("android_link_codes").insert({
          code_hash: codeHash,
          user_id: user.id,
          expires_at: expiresAt,
        });
        if (!insertError) {
          return response({ code, expires_in: CODE_TTL_SECONDS });
        }
        // A collision is extraordinarily unlikely; retry only for duplicate-key errors.
        if (!/duplicate key|unique constraint/i.test(insertError.message)) {
          console.error("android-auth insert code failed:", insertError.message);
          return response({ error: "code_create_failed" }, 500);
        }
      }
      return response({ error: "code_create_failed" }, 500);
    }

    if (body?.action === "redeem_code") {
      // Six-character codes are protected by a database-backed per-IP attempt limit.
      // Hash the address before storage so raw client IPs are never persisted.
      const forwardedFor = req.headers.get("x-forwarded-for") ?? "";
      const clientIp = (req.headers.get("cf-connecting-ip") ?? forwardedFor.split(",")[0] ?? "").trim() || "unknown";
      const ipHash = await sha256Hex(clientIp);
      const { data: allowed, error: rateLimitError } = await admin.rpc(
        "consume_android_link_attempt",
        { p_ip_hash: ipHash },
      );
      if (rateLimitError) {
        console.error("android-auth rate limit failed:", rateLimitError.message);
        return response({ error: "rate_limit_unavailable" }, 503);
      }
      if (allowed !== true) {
        return response({ error: "too_many_attempts" }, 429);
      }

      const code = typeof body.code === "string"
        ? body.code.toUpperCase().replace(/[\s-]/g, "")
        : "";
      if (!new RegExp("^[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{" + CODE_LENGTH + "}$").test(code)) {
        return response({ error: "invalid_or_expired_code" }, 401);
      }

      const codeHash = await sha256Hex(code);
      // A single UPDATE ... RETURNING consumes the code atomically. Concurrent
      // redemption attempts cannot both receive the linked user ID.
      const { data: userId, error: consumeError } = await admin.rpc(
        "consume_android_link_code",
        { p_code_hash: codeHash },
      );
      if (consumeError) {
        console.error("android-auth consume code failed:", consumeError.message);
        return response({ error: "code_redeem_failed" }, 500);
      }
      if (typeof userId !== "string") {
        return response({ error: "invalid_or_expired_code" }, 401);
      }

      const session = await createSessionForUser(userId);
      if (!session) return response({ error: "session_create_failed" }, 500);
      return response(session);
    }

    return response({ error: "invalid_action" }, 400);
  } catch (error) {
    console.error("android-auth request failed:", error instanceof Error ? error.message : "unknown");
    return response({ error: "request_failed" }, 400);
  }
});
