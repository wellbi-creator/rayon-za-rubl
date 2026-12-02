// Telegram Mini App authentication for Supabase.
// Required Edge Function secrets:
//   TELEGRAM_BOT_TOKEN
//   SUPABASE_URL
//   SUPABASE_SERVICE_ROLE_KEY
// Optional:
//   INITDATA_MAX_AGE_SEC (defaults to 3600)

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function response(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

function hex(buffer: ArrayBuffer): string {
  return Array.from(new Uint8Array(buffer), (b) => b.toString(16).padStart(2, "0")).join("");
}

async function hmac(key: Uint8Array, value: string): Promise<ArrayBuffer> {
  // Copy into a fresh ArrayBuffer so Deno's WebCrypto BufferSource typings
  // do not widen the backing store to ArrayBufferLike.
  const keyData = new ArrayBuffer(key.byteLength);
  new Uint8Array(keyData).set(key);
  const cryptoKey = await crypto.subtle.importKey(
    "raw", keyData, { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  return crypto.subtle.sign("HMAC", cryptoKey, new TextEncoder().encode(value));
}

async function validateInitData(initData: string, botToken: string) {
  const params = new URLSearchParams(initData);
  const receivedHash = params.get("hash");
  if (!receivedHash || !/^[a-f0-9]{64}$/i.test(receivedHash)) {
    throw new Error("invalid_init_data");
  }

  params.delete("hash");
  // Telegram Web Apps signature: HMAC_SHA256("WebAppData", bot_token),
  // then HMAC_SHA256(secret_key, data_check_string).
  const secret = new Uint8Array(await hmac(
    new TextEncoder().encode("WebAppData"), botToken,
  ));
  const checkString = Array.from(params.entries())
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([key, value]) => `${key}=${value}`)
    .join("\n");
  const calculatedHash = hex(await hmac(secret, checkString));

  const a = new TextEncoder().encode(calculatedHash);
  const b = new TextEncoder().encode(receivedHash.toLowerCase());
  if (a.length !== b.length) throw new Error("invalid_signature");
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  if (diff !== 0) throw new Error("invalid_signature");

  const authDate = Number(params.get("auth_date"));
  const maxAge = Number(Deno.env.get("INITDATA_MAX_AGE_SEC") ?? "3600");
  const now = Math.floor(Date.now() / 1000);
  if (!Number.isFinite(authDate) || authDate > now + 60 || now - authDate > maxAge) {
    throw new Error("expired_init_data");
  }

  const userRaw = params.get("user");
  if (!userRaw) throw new Error("missing_telegram_user");
  const user = JSON.parse(userRaw);
  if (!user?.id) throw new Error("missing_telegram_user_id");
  return user;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return response({ error: "method_not_allowed" }, 405);

  try {
    const botToken = Deno.env.get("TELEGRAM_BOT_TOKEN");
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!botToken || !supabaseUrl || !serviceRoleKey) {
      console.error("telegram-auth: missing required Supabase secrets");
      return response({ error: "server_not_configured" }, 500);
    }

    const body = await req.json();
    if (typeof body?.initData !== "string" || body.initData.length > 10_000) {
      return response({ error: "invalid_request" }, 400);
    }

    const tgUser = await validateInitData(body.initData, botToken);
    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const email = `telegram_${tgUser.id}@users.telegram.local`;

    // Create a Supabase Auth user once per Telegram account.
    let { data: created, error: createError } = await admin.auth.admin.createUser({
      email,
      email_confirm: true,
      password: `${crypto.randomUUID()}-${crypto.randomUUID()}`,
      user_metadata: {
        telegram_id: String(tgUser.id),
        username: tgUser.username ?? null,
        first_name: tgUser.first_name ?? null,
        last_name: tgUser.last_name ?? null,
        photo_url: tgUser.photo_url ?? null,
      },
    });

    if (createError && !/already|exists|registered/i.test(createError.message)) {
      console.error("telegram-auth createUser:", createError.message);
      return response({ error: "account_create_failed" }, 500);
    }

    // Refresh Telegram profile metadata on subsequent logins.
    let userId = created?.user?.id;
    if (!userId) {
      const { data: list, error: listError } = await admin.auth.admin.listUsers({
        page: 1, perPage: 1000,
      });
      if (listError) {
        console.error("telegram-auth listUsers:", listError.message);
        return response({ error: "account_lookup_failed" }, 500);
      }
      const existing = list.users.find((u) => u.email?.toLowerCase() === email.toLowerCase());
      if (!existing) return response({ error: "account_lookup_failed" }, 500);
      userId = existing.id;
      const { error: updateError } = await admin.auth.admin.updateUserById(userId, {
        user_metadata: {
          telegram_id: String(tgUser.id),
          username: tgUser.username ?? null,
          first_name: tgUser.first_name ?? null,
          last_name: tgUser.last_name ?? null,
          photo_url: tgUser.photo_url ?? null,
        },
      });
      if (updateError) {
        console.error("telegram-auth updateUser:", updateError.message);
        return response({ error: "account_update_failed" }, 500);
      }
    }

    // Issue a normal Supabase access/refresh-token pair via a one-time magic link.
    const { data: link, error: linkError } = await admin.auth.admin.generateLink({
      type: "magiclink", email,
    });
    const tokenHash = link?.properties?.hashed_token;
    if (linkError || !tokenHash) {
      console.error("telegram-auth generateLink:", linkError?.message ?? "missing token hash");
      return response({ error: "session_create_failed" }, 500);
    }

    const publicClient = createClient(supabaseUrl, Deno.env.get("SUPABASE_ANON_KEY") ?? "", {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: sessionData, error: verifyError } = await publicClient.auth.verifyOtp({
      type: "magiclink", token_hash: tokenHash,
    });
    if (verifyError || !sessionData.session) {
      console.error("telegram-auth verifyOtp:", verifyError?.message ?? "session missing");
      return response({ error: "session_create_failed" }, 500);
    }

    return response({
      access_token: sessionData.session.access_token,
      refresh_token: sessionData.session.refresh_token,
      expires_in: sessionData.session.expires_in,
      user: {
        id: userId,
        telegram_id: tgUser.id,
        username: tgUser.username ?? null,
        first_name: tgUser.first_name ?? null,
        photo_url: tgUser.photo_url ?? null,
      },
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "unknown_error";
    const status = message.startsWith("invalid_") || message.startsWith("expired_") ||
      message.startsWith("missing_") ? 401 : 400;
    return response({ error: "telegram_auth_failed", reason: message }, status);
  }
});
