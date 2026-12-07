// iOS sign-in to an existing Telegram game account.
// Public actions: create_request, poll_request.
// Telegram webhook: send Telegram updates to this function and set
// TELEGRAM_WEBHOOK_SECRET as the Bot API webhook secret_token.
// Required secrets: BOT_TOKEN, TELEGRAM_BOT_USERNAME, TELEGRAM_WEBHOOK_SECRET,
// SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, SUPABASE_ANON_KEY.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const BOT_TOKEN = Deno.env.get("BOT_TOKEN") ?? "";
const BOT_USERNAME = (Deno.env.get("TELEGRAM_BOT_USERNAME") ?? "rayon_zarubl_bot").replace(/^@/, "");
const WEBHOOK_SECRET = Deno.env.get("TELEGRAM_WEBHOOK_SECRET") ?? "";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const REQUEST_TTL_SECONDS = 5 * 60;

const corsHeaders = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type Json = Record<string, unknown>;

function response(body: Json, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

function adminClient() {
  return createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
}

function publicClient() {
  return createClient(SUPABASE_URL, ANON_KEY, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
}

function base64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function randomChallenge(): string {
  return base64Url(crypto.getRandomValues(new Uint8Array(32)));
}

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function safeEqual(left: string, right: string): boolean {
  const a = new TextEncoder().encode(left);
  const b = new TextEncoder().encode(right);
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

function telegramId(value: unknown): number | null {
  const id = typeof value === "number" ? value : Number(value);
  return Number.isSafeInteger(id) && id > 0 ? id : null;
}

async function telegramApi(method: string, payload: Json) {
  const result = await fetch("https://api.telegram.org/bot" + BOT_TOKEN + "/" + method, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  const data = await result.json().catch(() => null);
  if (!result.ok || !data?.ok) throw new Error("telegram_api_failed");
  return data.result;
}

async function sendText(chatId: number, text: string, replyMarkup?: Json) {
  const payload: Json = { chat_id: chatId, text };
  if (replyMarkup) payload.reply_markup = replyMarkup;
  await telegramApi("sendMessage", payload);
}

async function getProfileForTelegram(admin: ReturnType<typeof adminClient>, tgId: number) {
  const { data, error } = await admin.from("profiles").select("id")
    .eq("tg_id", tgId).maybeSingle();
  if (error) throw new Error("profile_lookup_failed");
  return data as { id: string } | null;
}

async function createRequest(req: Request) {
  if (!BOT_TOKEN || !BOT_USERNAME || !SUPABASE_URL || !SERVICE_ROLE_KEY || !ANON_KEY) {
    return response({ error: "server_not_configured" }, 500);
  }
  if (!/^[A-Za-z0-9_]{5,32}$/.test(BOT_USERNAME)) {
    return response({ error: "bot_username_not_configured" }, 500);
  }

  const admin = adminClient();
  const forwarded = req.headers.get("cf-connecting-ip") ??
    (req.headers.get("x-forwarded-for") ?? "").split(",")[0] ?? "";
  const ip = forwarded.trim() || "unknown";
  const ipHash = await sha256(ip);
  const { data: allowed, error: limitError } = await admin.rpc(
    "consume_ios_telegram_link_attempt", { p_ip_hash: ipHash },
  );
  if (limitError || allowed !== true) {
    return response({ error: limitError ? "rate_limit_unavailable" : "too_many_requests" },
      limitError ? 503 : 429);
  }

  const challenge = randomChallenge();
  const challengeHash = await sha256(challenge);
  const expiresAt = new Date(Date.now() + REQUEST_TTL_SECONDS * 1000).toISOString();

  // Prune old challenge records only; no player/account data is touched.
  await admin.from("ios_telegram_link_requests").delete()
    .lt("expires_at", new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString());

  const { error } = await admin.from("ios_telegram_link_requests").insert({
    challenge_hash: challengeHash,
    expires_at: expiresAt,
  });
  if (error) {
    console.error("ios-telegram-link create request failed");
    return response({ error: "request_create_failed" }, 500);
  }

  const botUrl = "https://t.me/" + BOT_USERNAME + "?start=ios_" + challenge;
  return response({ challenge, bot_url: botUrl, expires_in: REQUEST_TTL_SECONDS });
}

async function pollRequest(body: Json) {
  const challenge = typeof body.challenge === "string" ? body.challenge : "";
  if (!/^[A-Za-z0-9_-]{40,64}$/.test(challenge)) {
    return response({ error: "invalid_or_expired_request" }, 401);
  }

  const admin = adminClient();
  const challengeHash = await sha256(challenge);
  const { data: request, error } = await admin.from("ios_telegram_link_requests")
    .select("id,status,expires_at,telegram_user_id,telegram_username,telegram_first_name,consumed_at")
    .eq("challenge_hash", challengeHash).maybeSingle();
  if (error || !request) return response({ error: "invalid_or_expired_request" }, 401);
  if (new Date(request.expires_at).getTime() <= Date.now()) {
    return response({ status: "expired" });
  }
  if (request.status === "pending") return response({ status: "pending" });
  if (request.status === "cancelled" || request.status !== "confirmed" || request.consumed_at) {
    return response({ status: "expired" });
  }

  // The app must display this Telegram identity and ask the player to confirm
  // once more before calling complete_request. This prevents a stolen bot link
  // from silently switching the iOS app to an unexpected account.
  return response({
    status: "awaiting_app_confirmation",
    telegram_user: {
      username: request.telegram_username,
      first_name: request.telegram_first_name,
    },
  });
}

async function completeRequest(body: Json) {
  const challenge = typeof body.challenge === "string" ? body.challenge : "";
  if (!/^[A-Za-z0-9_-]{40,64}$/.test(challenge)) {
    return response({ error: "invalid_or_expired_request" }, 401);
  }

  const admin = adminClient();
  const challengeHash = await sha256(challenge);
  const { data: request, error } = await admin.from("ios_telegram_link_requests")
    .select("id,status,expires_at,user_id,consumed_at")
    .eq("challenge_hash", challengeHash).maybeSingle();
  if (error || !request) return response({ error: "invalid_or_expired_request" }, 401);
  if (new Date(request.expires_at).getTime() <= Date.now() ||
      request.status !== "confirmed" || request.consumed_at ||
      typeof request.user_id !== "string") {
    return response({ error: "not_confirmed_or_expired" }, 409);
  }

  // Claim the confirmed request atomically. Only one app instance can receive
  // a session, even if requests arrive concurrently or the app retries.
  const { data: claimed, error: claimError } = await admin
    .from("ios_telegram_link_requests")
    .update({ consumed_at: new Date().toISOString() })
    .eq("id", request.id).eq("status", "confirmed").is("consumed_at", null)
    .select("user_id").maybeSingle();
  if (claimError || !claimed?.user_id) return response({ error: "request_already_used" }, 409);

  const { data: userData, error: userError } = await admin.auth.admin.getUserById(claimed.user_id);
  const email = userData.user?.email ?? "";
  // Only existing Telegram-auth users may receive a session through this flow.
  const telegramEmail = /^tg[0-9]+@telegram\.local$/i.test(email) ||
    /^telegram_[0-9]+@users\.telegram\.local$/i.test(email);
  if (userError || !userData.user || !telegramEmail) {
    console.error("ios-telegram-link refused non-Telegram auth user");
    return response({ error: "account_not_eligible" }, 403);
  }

  const { data: link, error: linkError } = await admin.auth.admin.generateLink({
    type: "magiclink", email,
  });
  const tokenHash = link?.properties?.hashed_token;
  if (linkError || !tokenHash) {
    console.error("ios-telegram-link session link creation failed");
    return response({ error: "session_create_failed" }, 500);
  }

  const { data: sessionData, error: verifyError } = await publicClient().auth.verifyOtp({
    type: "magiclink", token_hash: tokenHash,
  });
  if (verifyError || !sessionData.session) {
    console.error("ios-telegram-link session verification failed");
    return response({ error: "session_create_failed" }, 500);
  }

  return response({
    status: "complete",
    access_token: sessionData.session.access_token,
    refresh_token: sessionData.session.refresh_token,
    expires_in: sessionData.session.expires_in,
    user: { id: claimed.user_id },
  });
}

async function handleStart(update: any) {
  const message = update?.message;
  const fromId = telegramId(message?.from?.id);
  const chatId = telegramId(message?.chat?.id);
  if (!fromId || !chatId || message?.chat?.type !== "private" || fromId !== chatId) return;

  const text = typeof message.text === "string" ? message.text : "";
  const match = text.match(/^\/start(?:@\w+)?\s+ios_([A-Za-z0-9_-]{40,64})$/);
  if (!match) return;

  const admin = adminClient();
  const challengeHash = await sha256(match[1]);
  const { data: request, error } = await admin.from("ios_telegram_link_requests")
    .select("id,status,expires_at,telegram_user_id")
    .eq("challenge_hash", challengeHash).maybeSingle();

  if (error || !request || request.status !== "pending" ||
      new Date(request.expires_at).getTime() <= Date.now()) {
    await sendText(chatId, "Ссылка для входа устарела. Вернись в приложение и создай новую.");
    return;
  }

  const profile = await getProfileForTelegram(admin, fromId);
  if (!profile) {
    await sendText(chatId, "Не нашёл игровой аккаунт, связанный с этим Telegram. Войди сначала в игру через Telegram Mini App.");
    return;
  }

  const { data: attached, error: attachError } = await admin
    .from("ios_telegram_link_requests")
    .update({ telegram_user_id: fromId, started_at: new Date().toISOString() })
    .eq("id", request.id).eq("status", "pending")
    .gt("expires_at", new Date().toISOString())
    .or("telegram_user_id.is.null,telegram_user_id.eq." + fromId)
    .select("id").maybeSingle();

  if (attachError || !attached) {
    await sendText(chatId, "Эта ссылка уже открыта в другом Telegram-аккаунте или устарела. Создай новую в приложении.");
    return;
  }

  await sendText(chatId, "Подтверди вход в отдельное приложение «Район за рубль». Если ты не запускал вход на своём iPhone, нажми «Отмена».", {
    inline_keyboard: [[
      { text: "Подтвердить вход", callback_data: "ios_confirm:" + request.id },
      { text: "Отмена", callback_data: "ios_cancel:" + request.id },
    ]],
  });
}

async function handleCallback(update: any) {
  const query = update?.callback_query;
  const fromId = telegramId(query?.from?.id);
  const message = query?.message;
  const chatId = telegramId(message?.chat?.id);
  const data = typeof query?.data === "string" ? query.data : "";
  const match = data.match(/^ios_(confirm|cancel):([0-9a-f-]{36})$/i);
  if (!query?.id) return;

  let answer = "Не удалось подтвердить запрос. Создай новую ссылку в приложении.";
  try {
    if (!fromId || !chatId || message?.chat?.type !== "private" || fromId !== chatId || !match) {
      await telegramApi("answerCallbackQuery", { callback_query_id: query.id, text: answer, show_alert: true });
      return;
    }

    const admin = adminClient();
    const { data: request, error } = await admin.from("ios_telegram_link_requests")
      .select("id,status,expires_at,telegram_user_id")
      .eq("id", match[2]).maybeSingle();

    if (error || !request || request.status !== "pending" ||
        Number(request.telegram_user_id) !== fromId ||
        new Date(request.expires_at).getTime() <= Date.now()) {
      await telegramApi("answerCallbackQuery", { callback_query_id: query.id, text: answer, show_alert: true });
      return;
    }

    if (match[1] === "cancel") {
      const { data: cancelled } = await admin.from("ios_telegram_link_requests")
        .update({ status: "cancelled" })
        .eq("id", request.id).eq("status", "pending").eq("telegram_user_id", fromId)
        .select("id").maybeSingle();
      if (cancelled) {
        answer = "Вход отменён.";
        await telegramApi("editMessageText", {
          chat_id: chatId, message_id: message.message_id, text: "Вход в приложение отменён.",
        });
      }
    } else {
      const profile = await getProfileForTelegram(admin, fromId);
      if (!profile) {
        answer = "Игровой аккаунт для этого Telegram не найден.";
      } else {
        const { data: confirmed } = await admin.from("ios_telegram_link_requests")
          .update({
            status: "confirmed",
            user_id: profile.id,
            telegram_username: typeof query.from.username === "string" ? query.from.username : null,
            telegram_first_name: typeof query.from.first_name === "string" ? query.from.first_name : null,
            confirmed_at: new Date().toISOString(),
          })
          .eq("id", request.id).eq("status", "pending")
          .eq("telegram_user_id", fromId).gt("expires_at", new Date().toISOString())
          .select("id").maybeSingle();

        if (confirmed) {
          answer = "Вход подтверждён. Вернись в приложение.";
          await telegramApi("editMessageText", {
            chat_id: chatId, message_id: message.message_id,
            text: "Вход подтверждён. Можешь вернуться в приложение «Район за рубль».",
          });
        }
      }
    }
  } catch {
    answer = "Произошла ошибка. Попробуй создать новую ссылку в приложении.";
  }

  await telegramApi("answerCallbackQuery", {
    callback_query_id: query.id, text: answer, show_alert: true,
  });
}

async function handlePreCheckout(update: any) {
  const query = update?.pre_checkout_query;
  if (!query?.id) return;
  const fromId = telegramId(query.from?.id);
  const payload = typeof query.invoice_payload === "string" ? query.invoice_payload : "";
  const errorMessage = "Счёт недействителен. Открой магазин и создай новый счёт.";
  let ok = false;
  try {
    if (fromId && payload && query.currency === "XTR" && Number.isSafeInteger(query.total_amount)) {
      const admin = adminClient();
      const { data: order, error: orderError } = await admin.from("stars_orders")
        .select("user_id,stars_price,status,expires_at,product_type,item_key,currency_amount").eq("invoice_payload", payload).maybeSingle();
      if (!orderError && order && order.status === "pending" &&
          new Date(order.expires_at).getTime() > Date.now() &&
          Number(order.stars_price) === Number(query.total_amount)) {
        const { data: profile, error: profileError } = await admin.from("profiles")
          .select("id").eq("tg_id", fromId).maybeSingle();
        ok = !profileError && profile?.id === order.user_id;
        if (ok && order.product_type === "currency" && (!Number.isSafeInteger(Number(order.currency_amount)) || Number(order.currency_amount) <= 0)) ok = false;\n        if (ok && (order.product_type === "avatar" || order.product_type === "frame")) {
          const { data: owned, error: ownedError } = await admin.from("player_unlocks")
            .select("id").eq("user_id", order.user_id).eq("kind", order.product_type)
            .eq("ref", order.item_key).is("consumed_at", null).limit(1);
          if (ownedError || (owned && owned.length > 0)) ok = false;
        }
      }
    }
    await telegramApi("answerPreCheckoutQuery", {
      pre_checkout_query_id: query.id,
      ok,
      ...(ok ? {} : { error_message: errorMessage }),
    });
  } catch {
    await telegramApi("answerPreCheckoutQuery", {
      pre_checkout_query_id: query.id,
      ok: false,
      error_message: errorMessage,
    });
  }
}

async function handleSuccessfulPayment(update: any) {
  const message = update?.message;
  const payment = message?.successful_payment;
  const tgId = telegramId(message?.from?.id);
  const chatId = telegramId(message?.chat?.id);
  if (!payment || !tgId || !chatId) throw new Error("invalid_successful_payment_update");
  const admin = adminClient();
  const { data, error } = await admin.rpc("fulfill_stars_order", {
    p_invoice_payload: String(payment.invoice_payload ?? ""),
    p_telegram_user_id: tgId,
    p_currency: String(payment.currency ?? ""),
    p_total_amount: Number(payment.total_amount),
    p_charge_id: String(payment.telegram_payment_charge_id ?? ""),
  });
  if (error || !data?.ok) throw new Error("stars_fulfillment_failed");
  const reward = Number(data.currency_amount || 0);\n  await sendText(chatId, reward > 0\n    ? `⭐ Оплата подтверждена! На баланс «Района за рубль» начислено ${reward.toLocaleString("ru-RU")} ₽. Вернись в игру и обнови баланс.`\n    : "⭐ Оплата подтверждена! Предмет добавлен в твой игровой аккаунт. Вернись в «Район за рубль» и обнови магазин.");
}


async function setupStarsWebhook(req: Request) {
  const auth = req.headers.get("authorization") ?? "";
  const match = auth.match(/^Bearer\s+(.+)$/i);
  if (!match?.[1] || !ANON_KEY || !SERVICE_ROLE_KEY) {
    return response({ error: "unauthorized" }, 401);
  }

  const { data: authData, error: authError } = await publicClient().auth.getUser(match[1]);
  const user = authData?.user;
  if (authError || !user?.id) return response({ error: "unauthorized" }, 401);

  const admin = adminClient();
  const { data: adminRow, error: adminError } = await admin.from("admin_users")
    .select("role").eq("user_id", user.id).maybeSingle();
  if (adminError || adminRow?.role !== "owner") {
    return response({ error: "forbidden" }, 403);
  }

  if (!BOT_TOKEN || !WEBHOOK_SECRET ||
      !/^[A-Za-z0-9_-]{1,256}$/.test(WEBHOOK_SECRET)) {
    return response({ error: "telegram_webhook_not_configured" }, 503);
  }

  const webhookUrl = SUPABASE_URL + "/functions/v1/ios-telegram-link";
  await telegramApi("setWebhook", {
    url: webhookUrl,
    secret_token: WEBHOOK_SECRET,
    allowed_updates: ["message", "callback_query", "pre_checkout_query"],
    drop_pending_updates: false,
  });
  const info = await telegramApi("getWebhookInfo", {});
  const allowed = Array.isArray(info?.allowed_updates) ? info.allowed_updates : [];
  const ready = info?.url === webhookUrl &&
    allowed.includes("message") &&
    allowed.includes("callback_query") &&
    allowed.includes("pre_checkout_query");
  if (!ready) {
    console.error("Telegram webhook verification failed");
    return response({ error: "webhook_verification_failed" }, 502);
  }

  return response({
    ok: true,
    webhook_url: webhookUrl,
    allowed_updates: allowed,
    pending_update_count: Number(info.pending_update_count ?? 0),
    last_error_message: typeof info.last_error_message === "string" ? info.last_error_message : null,
  });
}

async function handleWebhook(req: Request, update: any) {
  const supplied = req.headers.get("x-telegram-bot-api-secret-token") ?? "";
  if (!WEBHOOK_SECRET || !safeEqual(supplied, WEBHOOK_SECRET)) {
    return new Response("unauthorized", { status: 401 });
  }
  if (!BOT_TOKEN || !SUPABASE_URL || !SERVICE_ROLE_KEY) {
    return new Response("not configured", { status: 500 });
  }

  try {
    if (update?.pre_checkout_query) await handlePreCheckout(update);
    else if (update?.message?.successful_payment) await handleSuccessfulPayment(update);
    else if (update?.message) await handleStart(update);
    else if (update?.callback_query) await handleCallback(update);
    return new Response("ok", { status: 200 });
  } catch {
    // Do not return secrets, challenge values, or raw Telegram payloads to logs.
    console.error("ios-telegram-link webhook processing failed");
    return new Response("temporary failure", { status: 500 });
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return response({ error: "method_not_allowed" }, 405);

  let body: any;
  try {
    body = await req.json();
  } catch {
    return response({ error: "invalid_json" }, 400);
  }

  // Telegram updates are distinguished from app requests by update_id and
  // authenticated exclusively with the Bot API secret-token header.
  if (body && Number.isSafeInteger(body.update_id)) return await handleWebhook(req, body);

  try {
    if (!SUPABASE_URL || !SERVICE_ROLE_KEY || !ANON_KEY) {
      return response({ error: "server_not_configured" }, 500);
    }
    if (body?.action === "create_request") return await createRequest(req);
    if (body?.action === "poll_request") return await pollRequest(body);
    if (body?.action === "complete_request") return await completeRequest(body);
    if (body?.action === "setup_stars_webhook") return await setupStarsWebhook(req);
    return response({ error: "invalid_action" }, 400);
  } catch {
    console.error("ios-telegram-link request failed");
    return response({ error: "request_failed" }, 500);
  }
});
