// Клиент сервера: вход через Telegram и вызовы игровых функций.
// Клиент ничего не считает сам: цены, время и награды определяет сервер.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { SocialLogin } from "@capgo/capacitor-social-login";
import { SUPABASE_URL, SUPABASE_ANON_KEY } from "../config.js";

export const sb = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, { auth: { persistSession: true, autoRefreshToken: true } });
 
// Native iOS Apple Sign-In. Linking preserves the current Telegram game account.
const APPLE_BUNDLE_ID = "com.rayonzarubl.game";
let appleNativeInitialized = false;

async function initializeAppleNative() {
  if (appleNativeInitialized) return;
  await SocialLogin.initialize({ apple: { clientId: APPLE_BUNDLE_ID } });
  appleNativeInitialized = true;
}

async function getAppleIdentityToken() {
  await initializeAppleNative();
  const response = await SocialLogin.login({
    provider: "apple",
    options: { scopes: ["email", "name"] },
  });
  const token = response?.result?.idToken;
  if (!token) throw new Error("Apple не вернул токен авторизации");
  return token;
}

export async function linkAppleToCurrentAccount() {
  const { data: before, error: sessionError } = await sb.auth.getSession();
  if (sessionError) throw sessionError;
  const currentUserId = before.session?.user?.id;
  if (!currentUserId) throw new Error("Сначала войдите в игру через Telegram");

  const token = await getAppleIdentityToken();
  const { data, error } = await sb.auth.linkIdentity({
    provider: "apple",
    token,
  });
  if (error) throw error;

  const { data: after, error: afterError } = await sb.auth.getSession();
  if (afterError) throw afterError;
  if (after.session?.user?.id !== currentUserId) {
    throw new Error("Аккаунт изменился во время привязки. Войдите через Telegram и проверьте профиль.");
  }
  return data;
}

export async function loginWithApple() {
  const token = await getAppleIdentityToken();
  const { data, error } = await sb.auth.signInWithIdToken({
    provider: "apple",
    token,
  });
  if (error) throw error;
  return data;
}

// Native iOS Google linking: only attach Google to the already authenticated game account.
const GOOGLE_IOS_CLIENT_ID = "340708814347-j29gquqjsgu1jah4ksmekdgbpm8ahj55.apps.googleusercontent.com";
let googleNativeInitialized = false;

export async function linkGoogleToCurrentAccount() {
  const { data: before, error: sessionError } = await sb.auth.getSession();
  if (sessionError) throw sessionError;
  const currentUserId = before.session?.user?.id;
  if (!currentUserId) throw new Error("Сначала войдите в игру через Telegram");

  if (!googleNativeInitialized) {
    await SocialLogin.initialize({
      google: { iOSClientId: GOOGLE_IOS_CLIENT_ID, mode: "online" },
    });
    googleNativeInitialized = true;
  }

  const response = await SocialLogin.login({
    provider: "google",
    options: { scopes: ["email", "profile"] },
  });
  const result = response?.result || {};
  const idToken = result.idToken;
  const accessToken = result.accessToken?.token;
  if (!idToken) throw new Error("Google не вернул ID-токен");

  const { data, error } = await sb.auth.linkIdentity({
    provider: "google",
    token: idToken,
    ...(accessToken ? { access_token: accessToken } : {}),
  });
  if (error) throw error;

  const { data: after, error: afterError } = await sb.auth.getSession();
  if (afterError) throw afterError;
  if (after.session?.user?.id !== currentUserId) {
    throw new Error("Аккаунт изменился во время привязки. Войдите через Telegram и проверьте профиль.");
  }
  return data;
}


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

// iOS: короткоживущий Telegram challenge. Сам challenge остаётся только в памяти экрана входа.
async function iosTelegramAction(action, challenge) {
  const response = await fetch(`${SUPABASE_URL}/functions/v1/ios-telegram-link`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
    },
    body: JSON.stringify(challenge ? { action, challenge } : { action }),
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) {
    const error = new Error(data.error || "ios_telegram_request_failed");
    error.code = data.error || "ios_telegram_request_failed";
    throw error;
  }
  return data;
}

export const iosTelegramAuth = {
  createRequest: () => iosTelegramAction("create_request"),
  pollRequest: (challenge) => iosTelegramAction("poll_request", challenge),
  completeRequest: async (challenge) => {
    const data = await iosTelegramAction("complete_request", challenge);
    const { error } = await sb.auth.setSession({
      access_token: data.access_token,
      refresh_token: data.refresh_token,
    });
    if (error) throw error;
    return data;
  },
};

// Понятные сообщения для ошибок сервера
const ERR = {
  insufficient_funds: "Не хватает денег", already_owned: "Уже куплено", story_property: "Этот дом нельзя купить",
  already_started: "Работа уже запущена", locked: "Сначала выполните предыдущую работу", no_tool: "Не хватает инструмента",
  not_owner: "Сначала купите объект", bad_level: "Уровень уже изменился, обновите экран", not_complete: "Задание не выполнено",
  already_claimed: "Награда уже получена", not_authenticated: "Нужно войти заново",
  minigame_cooldown: "Эта мини-игра пока на паузе. Подождите 3 минуты.", minigame_in_progress: "Сначала завершите текущую мини-игру.", minigame_session_expired: "Время игровой сессии истекло. Запустите игру заново.",
  minigame_too_fast: "Слишком быстро. Завершите мини-игру до конца.",
  bad_event_choice: "Такого варианта нет", event_not_active: "Это событие уже завершено или устарело.",
  unknown_business: "Такого предприятия нет в каталоге", object_unavailable: "Этот объект временно снят с продажи", level_too_low: "Пока не хватает уровня репутации для этого бизнеса", max_level: "Предприятие уже улучшено до максимального уровня",
  locked_avatar: "Этот аватар ещё не разблокирован", locked_frame: "Эта рамка ещё не разблокирована",
  invalid_avatar: "Неизвестный системный аватар", invalid_avatar_frame: "Неизвестная рамка",
  invalid_avatar_data: "Не удалось проверить изображение аватара", invalid_avatar_kind: "Неизвестный тип аватара",
  bad_racing_mode: "Неизвестный режим гонки", bad_racing_difficulty: "Неизвестная сложность трассы",
  racing_track_unavailable: "Эта трасса временно недоступна", racing_car_not_owned: "Эта машина не принадлежит вам или сейчас недоступна",
  racing_car_broken: "Эта машина требует ремонта перед гонкой", racing_in_progress: "Сначала завершите текущий заезд",
  racing_cooldown: "Небольшая пауза перед следующим заездом. Попробуйте через пару минут.",
  racing_session_not_found: "Гоночная сессия не найдена", racing_session_expired: "Время гоночной сессии истекло",
  racing_paused: "Сначала возобновите заезд",
  racing_too_fast: "Заезд завершился слишком быстро", racing_not_finished: "Трасса ещё не пройдена",
  bad_racing_actions: "Не удалось проверить управление в заезде", bad_racing_action: "Некорректные данные управления",
  impossible_racing_control: "Слишком частые или невозможные переключения полос",
  bad_racing_session: "Некорректная гоночная сессия", bad_racing_metric: "Неизвестный тип гоночного рейтинга",
};
async function call(fn, args = {}) {
  const { data, error } = await sb.rpc(fn, args);
  if (error) { const e = new Error(ERR[error.message] || error.message); e.code = error.message; throw e; }
  return data;
}

export const api = {
  bootstrap: () => call("game_bootstrap"),
  buyProperty: (id) => call("buy_property", { p_id: id }),
  startWork: (id) => call("start_work", { p_work: id }),
  buyTool: (id, toLevel) => call("buy_tool", { p_tool: id, p_to: toLevel }),
  claimTask: (id) => call("claim_task", { p_task: id }),
  claimDaily: () => call("claim_daily"),
  claimRent: (id = null) => call("claim_rent", { p_id: id }),
  startDistrict: (id) => call("start_district", { p_obj: id }),
  buyBusiness: (id) => call("buy_business", { p_business: id }),
  setMyTitle: (title) => call("set_my_title", { p_title: title }),
  talk: () => call("bump_talk"),
  readAll: () => call("mark_notifications_read"),
  resetMyGame: () => call("reset_my_game"),
  checkAchievements: () => call("check_my_achievements", { p_timezone_offset: new Date().getTimezoneOffset() }),
  startMinigame: (id) => call("start_minigame", { p_game_id: id }),
  finishMinigame: (sessionId, score) => call("finish_minigame", { p_session_id: sessionId, p_score: score }),
  minigameStatus: () => call("get_minigame_status"),
  startRace: (mode, difficulty, carId) => call("start_race", {
    p_mode: mode, p_difficulty: difficulty || "normal", p_car_id: carId,
  }),
  finishRace: (sessionId, actions = []) => call("finish_race", {
    p_session_id: sessionId, p_actions: actions,
  }),
  pauseRace: (sessionId) => call("pause_race", { p_session_id: sessionId }),
  resumeRace: (sessionId) => call("resume_race", { p_session_id: sessionId }),
  abandonRace: (sessionId) => call("abandon_race", { p_session_id: sessionId }),
  racingStats: () => call("get_my_racing_stats"),
  racingLeaderboard: (metric = "distance", limit = 20) => call("get_racing_leaderboard", {
    p_metric: metric, p_limit: limit,
  }),
  getRandomEvent: (weather = null, winter = false) => call("get_random_event", { p_weather: weather, p_winter: winter }),
  resolveRandomEvent: (eventId, choice) => call("resolve_random_event", { p_event_id: eventId, p_choice: choice }),
  myAchievementShelf: () => call("get_my_achievement_shelf"),
  setAchievementShelf: (ids) => call("set_my_achievement_shelf", { p_ids: ids }),
  myAchievements: async () => {
    const { data, error } = await sb.from("player_achievements")
      .select("achievement_id, earned_at")
      .order("earned_at", { ascending: false });
    if (error) throw error;
    return data || [];
  },
  catalog: async () => {
    const t = ["cat_properties", "cat_works", "cat_tools", "cat_tasks", "cat_cars", "cat_business"];
    const r = await Promise.all(t.map((n) => sb.from(n).select("*")));
    const failed = r.find((x) => x.error);
    if (failed) throw failed.error;
    return Object.fromEntries(t.map((n, i) => [n, r[i].data || []]));
  },
};


// Социальные функции профиля и рейтинга.
export const social = {
  myVisitors: (limit = 30) => call("get_my_profile_visitors", { p_limit: limit }),
  leaderboard: (metric = "earned", limit = 50) =>
    call("get_player_leaderboard", { p_metric: metric, p_limit: limit }),
  recordProfileVisit: (profileId) =>
    call("record_profile_visit", { p_profile_id: profileId }),
  publicProfile: (profileId) =>
    call("get_public_player_profile", { p_profile_id: profileId }).then((rows) => rows?.[0] || null),
  publicRacingStats: (profileId) => call("get_public_player_racing_stats", { p_profile_id: profileId }),
  updateMyProfile: (profile) => call("update_my_profile", {
    p_display_name: profile.display_name ?? null,
    p_bio: profile.bio ?? null,
    p_avatar_kind: profile.avatar_kind ?? null,
    p_avatar_data: profile.avatar_data ?? null,
    p_avatar_frame: profile.avatar_frame ?? null,
  }),
  ratingSummary: (profileId = null) => call("get_profile_rating_summary", { p_profile_id: profileId }),
  rateProfile: (profileId, value) => call("set_profile_rating", { p_profile_id: profileId, p_value: value }),
  buyCar: (model) => call("buy_car", { p_model: model }),
};

export const market = {
  listings: () => call("market_listings"),
  myCars: () => call("market_my_cars"),
  myListings: () => call("market_my_listings"),
  myTrades: () => call("market_my_trades"),
  createListing: (carId, price) => call("market_create_listing", { p_car_id: carId, p_price: Math.floor(price) }),
  cancelListing: (listingId) => call("market_cancel_listing", { p_listing_id: listingId }),
  buyListing: (listingId) => call("market_buy_listing", { p_listing_id: listingId }),
  buyCar: (model) => call("buy_car", { p_model: model }),
  moveCar: (carId, garageId) => call("move_car", { p_car: carId, p_garage: garageId }),
  tradeIn: (carId) => call("trade_in", { p_car: carId }),
};
