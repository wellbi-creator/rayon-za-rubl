// Create a Telegram Stars invoice for the currently authenticated game player.
// Telegram payment updates are handled by the existing ios-telegram-link webhook,
// so the bot keeps a single configured webhook URL and secret token.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const BOT_TOKEN = Deno.env.get("BOT_TOKEN") ?? "";
const corsHeaders = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

async function telegramApi(method: string, payload: Record<string, unknown>) {
  const response = await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/${method}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  const data = await response.json().catch(() => null);
  if (!response.ok || !data?.ok || typeof data.result !== "string") {
    throw new Error("telegram_invoice_failed");
  }
  return data.result as string;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  if (!SUPABASE_URL || !ANON_KEY || !BOT_TOKEN) return json({ error: "server_not_configured" }, 500);

  const auth = req.headers.get("authorization") ?? "";
  const token = auth.match(/^Bearer\s+(.+)$/i)?.[1] ?? "";
  if (!token) return json({ error: "not_authenticated" }, 401);

  const supabase = createClient(SUPABASE_URL, ANON_KEY, {
    auth: { autoRefreshToken: false, persistSession: false },
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
  const { data: userData, error: userError } = await supabase.auth.getUser(token);
  if (userError || !userData.user) return json({ error: "not_authenticated" }, 401);

  let productId = "";
  try {
    const body = await req.json();
    productId = typeof body?.product_id === "string" ? body.product_id.trim() : "";
  } catch {
    return json({ error: "invalid_json" }, 400);
  }
  if (!productId || productId.length > 100) return json({ error: "invalid_product" }, 400);

  const payload = `rzr_${crypto.randomUUID().replace(/-/g, "")}`;
  const { data: order, error: orderError } = await supabase.rpc("create_stars_order", {
    p_product_id: productId,
    p_invoice_payload: payload,
  });
  if (orderError?.message?.includes("stars_order_cooldown")) {
    return json({ error: "purchase_cooldown", retry_after_seconds: 60 }, 200);
  }
  if (orderError || !order?.invoice_payload || !Number.isSafeInteger(Number(order.stars_price))) {
    console.error("telegram-stars-invoice: order creation failed", orderError?.message ?? "invalid_order");
    return json({ error: "order_create_failed" }, 400);
  }

  try {
    const invoiceUrl = await telegramApi("createInvoiceLink", {
      title: String(order.title ?? "Покупка в Районе за рубль").slice(0, 32),
      description: "Покупка для игрового аккаунта «Район за рубль»".slice(0, 255),
      payload: order.invoice_payload,
      currency: "XTR",
      prices: [{ label: String(order.title ?? "Игровой предмет").slice(0, 32), amount: Number(order.stars_price) }],
    });
    return json({ invoice_url: invoiceUrl, order_id: order.id, stars_price: order.stars_price });
  } catch {
    await supabase.rpc("cancel_stars_order", { p_invoice_payload: payload });
    console.error("telegram-stars-invoice: Telegram could not create invoice");
    return json({ error: "invoice_unavailable" }, 502);
  }
});
