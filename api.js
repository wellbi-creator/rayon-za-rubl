// Клиент сервера: вход через Telegram и вызовы игровых функций.
// Клиент ничего не считает сам: цены, время и награды определяет сервер.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { SUPABASE_URL, SUPABASE_ANON_KEY } from "../config.js";

export const sb = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, { auth: { persistSession: true, autoRefreshToken: true } });

export async function login() {
  const tg = window.Telegram?.WebApp;
  if (!tg?.initData) throw new Error("Откройте игру из Telegram");
  tg.ready(); tg.expand();
  const r = await fetch(`${SUPABASE_URL}/functions/v1/telegram-auth`, {
    method: "POST",
    headers: { "Content-Type": "application/json", apikey: SUPABASE_ANON_KEY, Authorization: `Bearer ${SUPABASE_ANON_KEY}` },
    body: JSON.stringify({ initData: tg.initData }),
  });
  const d = await r.json();
  if (!r.ok) throw new Error(d.reason || d.error || "auth_failed");
  const { error } = await sb.auth.setSession({ access_token: d.access_token, refresh_token: d.refresh_token });
  if (error) throw error;
  return d;
}

// Понятные сообщения для ошибок сервера
const ERR = {
  insufficient_funds: "Не хватает денег", already_owned: "Уже куплено", story_property: "Этот дом нельзя купить",
  already_started: "Работа уже запущена", locked: "Сначала выполните предыдущую работу", no_tool: "Не хватает инструмента",
  not_owner: "Сначала купите объект", bad_level: "Уровень уже изменился, обновите экран", not_complete: "Задание не выполнено",
  already_claimed: "Награда уже получена", not_authenticated: "Нужно войти заново",
};
async function call(fn, args = {}) {
  const { data, error } = await sb.rpc(fn, args);
  if (error) { const e = new Error(ERR[error.message] || error.message); e.code = error.message; throw e; }
  return data;
}

// Социальные функции. Все действия используют текущую Supabase-сессию.
export const social = {
  // Записать посещение чужого профиля. Свой профиль сервер не учитывает.
  recordProfileVisit: (profileId) => call("record_profile_visit", { p_profile_id: profileId }),
  // Посетители текущего профиля, последние 30 по умолчанию.
  myVisitors: (limit = 30) => call("get_my_profile_visitors", { p_limit: limit }),
  // Общий рейтинг: earned (заработок), balance (баланс), xp (опыт).
  leaderboard: (metric = "earned", limit = 50) =>
    call("get_player_leaderboard", { p_metric: metric, p_limit: limit }),
};

export const api = {
  bootstrap: () => call("game_bootstrap"),
  buyProperty: (id) => call("buy_property", { p_id: id }),
  startWork: (id) => call("start_work", { p_work: id }),
  buyTool: (id, toLevel) => call("buy_tool", { p_tool: id, p_to: toLevel }),
  claimTask: (id) => call("claim_task", { p_task: id }),
  claimRent: (id = null) => call("claim_rent", { p_id: id }),
  talk: () => call("bump_talk"),
  readAll: () => call("mark_notifications_read"),
  catalog: async () => {
    const t = ["cat_properties", "cat_works", "cat_tools", "cat_tasks", "cat_cars"];
    const r = await Promise.all(t.map((n) => sb.from(n).select("*")));
    return Object.fromEntries(t.map((n, i) => [n, r[i].data || []]));
  },
};
