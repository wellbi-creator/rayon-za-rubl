// RAYON ADMIN — Scriptable iPhone panel
// Uses only the public Supabase publishable key. Never place service_role keys here.

const SUPABASE_URL = "https://orkyrzwtywwxctqdzhjn.supabase.co";
const SUPABASE_KEY = "sb_publishable_3V1fjmd_qSvW1QFcNtYmrw_z-bZqPkX";
const SESSION_KEY = "rayon_admin_session_v2";

const CATALOGS = [
  ["properties", "Дома и гаражи"],
  ["works", "Ремонтные работы"],
  ["tools", "Инструменты"],
  ["tasks", "Задания и награды"],
  ["cars", "Автосалон"],
  ["business", "Бизнес"],
  ["district", "Объекты района"],
  ["rep_levels", "Репутация"],
  ["daily", "Ежедневные награды"],
  ["streak_bonus", "Бонусы серии входов"]
];

const FIELDS = {
  properties: [["name","Название","text"],["price","Цена","number"],["flats","Количество квартир","number"],["rent_per_hour","Аренда в час","number"],["slots","Мест в гараже","number"]],
  works: [["name","Название","text"],["description","Описание","text"],["cost","Стоимость ремонта","number"],["minutes","Время ремонта, мин","number"],["tool","Инструмент","text"],["xp","Опыт","number"],["requires","Предыдущая работа (пусто = нет)","nullableText"],["sort","Порядок","number"]],
  tools: [["name","Название","text"],["category","Категория","text"],["base_price","Базовая цена","number"]],
  tasks: [["category","Категория","text"],["name","Название","text"],["description","Описание","text"],["metric","Метрика","text"],["target","Цель","number"],["reward","Награда ₽","number"],["xp","Опыт","number"],["enabled","Активно: true/false","boolean"]],
  cars: [["name","Название","text"],["class","Класс","text"],["price","Цена","number"],["hp","Мощность (л.с.)","number"]],
  business: [["name","Название","text"],["cost","Цена открытия","number"],["income_per_hour","Доход в час","number"],["min_level","Мин. уровень","number"]],
  district: [["name","Название","text"],["cost","Стоимость","number"],["minutes","Время, мин","number"],["rep","Репутация","number"],["xp","Опыт","number"],["min_level","Мин. уровень","number"]],
  rep_levels: [["name","Название уровня","text"],["need","Очки для уровня","number"],["money","Награда ₽","number"],["unlock","Разблокировка JSON (пусто = null)","json"]],
  daily: [["label","Подпись награды","text"],["money","Деньги ₽","number"],["xp","Опыт","number"],["tool_up","Улучшить инструмент: true/false","boolean"],["unlock","Разблокировка JSON (пусто = null)","json"]],
  streak_bonus: [["money","Деньги ₽","number"],["unlock","Разблокировка JSON (пусто = null)","json"]]
};

function fmt(value) {
  return Number(value || 0).toLocaleString("ru-RU");
}
function makeId() {
  try { return UUID.string(); } catch (e) {
    return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, function(c) {
      const r = Math.random() * 16 | 0;
      return (c === "x" ? r : (r & 3 | 8)).toString(16);
    });
  }
}
function parseJSON(text) {
  try { return JSON.parse(text); } catch (e) { return null; }
}
async function requestJSON(url, method, body, token) {
  const req = new Request(url);
  req.method = method || "GET";
  const headers = {
    "apikey": SUPABASE_KEY,
    "Content-Type": "application/json"
  };
  if (token && String(token).trim()) headers["Authorization"] = "Bearer " + String(token).trim();
  req.headers = headers;
  if (body !== undefined) req.body = JSON.stringify(body);
  const raw = await req.loadString();
  const data = parseJSON(raw);
  const status = req.response ? req.response.statusCode : 0;
  if (status < 200 || status >= 300) {
    const message = data && (data.message || data.msg || data.error_description || data.error) || raw || ("HTTP " + status);
    throw new Error(String(message));
  }
  return data === null ? raw : data;
}
function saveSession(data) {
  const expiresAt = data.expires_at || (Math.floor(Date.now() / 1000) + Number(data.expires_in || 3600));
  const session = {
    access_token: data.access_token,
    refresh_token: data.refresh_token,
    expires_at: expiresAt,
    user: data.user
  };
  Keychain.set(SESSION_KEY, JSON.stringify(session));
  return session;
}
function readSession() {
  try {
    if (!Keychain.contains(SESSION_KEY)) return null;
    const raw = Keychain.get(SESSION_KEY);
    const session = parseJSON(raw);
    if (!session || !session.access_token || !session.refresh_token) return null;
    return session;
  } catch (e) {
    // A missing Keychain item is a normal first-launch state.
    return null;
  }
}
function clearSession() {
  // Keychain.remove() can throw when the item does not exist.
  try {
    if (Keychain.contains(SESSION_KEY)) Keychain.remove(SESSION_KEY);
  } catch (e) {
    // No saved session is already the desired state.
  }
}
async function signIn() {
  const intro = await choose("Панель управления",
    "Управление игроками, балансом, каталогами и экономикой района.\n\nЗащищённое подключение к Supabase.",
    ["Войти в аккаунт администратора"]);
  if (intro !== 0) return false;
  const a = new Alert();
  a.title = "RAYON ADMIN";
  a.message = "Введи данные администратора Supabase.";
  a.addTextField("Email администратора");
  a.addSecureTextField("Пароль");
  a.addAction("Продолжить");
  a.addCancelAction("Отмена");
  const index = await a.presentAlert();
  if (index !== 0) return false;
  const email = a.textFieldValue(0).trim();
  const password = a.textFieldValue(1);
  if (!email || !password) throw new Error("Укажи email и пароль.");
  const data = await requestJSON(SUPABASE_URL + "/auth/v1/token?grant_type=password", "POST", {email:email,password:password}, null);
  saveSession(data);
  return true;
}
async function refreshSession(session) {
  if (!session || !session.refresh_token) return null;
  const data = await requestJSON(SUPABASE_URL + "/auth/v1/token?grant_type=refresh_token", "POST", {refresh_token:session.refresh_token}, null);
  return saveSession(data);
}
async function validateSession(session) {
  const user = await requestJSON(SUPABASE_URL + "/auth/v1/user", "GET", undefined, session.access_token);
  if (!user || !user.id) throw new Error("Сессия Supabase недействительна. Нужно войти заново.");
  session.user = user;
  Keychain.set(SESSION_KEY, JSON.stringify(session));
  return session;
}
async function ensureSession() {
  let s = readSession();
  if (!s || !s.refresh_token) {
    clearSession();
    const ok = await signIn();
    if (!ok) return null;
    s = readSession();
    return await validateSession(s);
  }
  try {
    s = await refreshSession(s);
    return await validateSession(s);
  } catch (e) {
    clearSession();
    const ok = await signIn();
    if (!ok) return null;
    s = readSession();
    try {
      return await validateSession(s);
    } catch (validationError) {
      clearSession();
      throw new Error("Не удалось подтвердить вход в Supabase: " + (validationError.message || validationError));
    }
  }
}
async function rpcWithSession(name, args, session) {
  return await requestJSON(SUPABASE_URL + "/rest/v1/rpc/" + name, "POST", args || {}, session.access_token);
}
async function rpc(name, args) {
  const s = await ensureSession();
  if (!s) throw new Error("Вход отменён.");
  return await rpcWithSession(name, args, s);
}
async function showMessage(title, message) {
  const table = new UITable();
  table.showSeparators = false;
  table.backgroundColor = new Color("#101114");
  const row = new UITableRow();
  row.height = 130;
  row.backgroundColor = new Color("#202228");
  row.isHeader = true;
  const cell = row.addText(String(title || "RAYON ADMIN"), String(message || ""));
  cell.titleColor = new Color("#FFFFFF");
  cell.titleFont = Font.boldSystemFont(18);
  cell.subtitleColor = new Color("#B7BFCC");
  cell.subtitleFont = Font.systemFont(13);
  table.addRow(row);
  const close = new UITableRow();
  close.height = 52;
  close.dismissOnSelect = true;
  close.backgroundColor = new Color("#101114");
  const closeCell = close.addText("Понятно");
  closeCell.titleColor = new Color("#4B83FF");
  closeCell.titleFont = Font.mediumSystemFont(15);
  table.addRow(close);
  await table.present();
}
async function choose(title, message, options) {
  // Dark, branded native Scriptable menu. No external dependencies.
  const table = new UITable();
  table.showSeparators = false;
  table.backgroundColor = new Color("#101114");
  let selected = -1;

  const header = new UITableRow();
  header.height = 92;
  header.backgroundColor = new Color("#101114");
  header.isHeader = true;
  const heading = header.addText("RAYON ADMIN  /  " + String(title || ""));
  heading.titleColor = new Color("#FFFFFF");
  heading.titleFont = Font.boldSystemFont(19);
  heading.subtitle = String(message || "");
  heading.subtitleColor = new Color("#A6ADBB");
  heading.subtitleFont = Font.systemFont(12);
  table.addRow(header);

  options.forEach(function(label, index) {
    const row = new UITableRow();
    row.height = 58;
    row.backgroundColor = new Color("#202228");
    row.dismissOnSelect = true;
    const cell = row.addText(String(label));
    cell.titleColor = new Color("#F4F6FA");
    cell.titleFont = Font.mediumSystemFont(15);
    row.onSelect = function() { selected = index; };
    table.addRow(row);
  });

  const back = new UITableRow();
  back.height = 48;
  back.backgroundColor = new Color("#101114");
  back.dismissOnSelect = true;
  const backCell = back.addText("‹  Назад");
  backCell.titleColor = new Color("#4B83FF");
  backCell.titleFont = Font.mediumSystemFont(14);
  back.onSelect = function() { selected = -1; };
  table.addRow(back);

  await table.present();
  return selected;
}
async function ask(title, message, placeholder, initial, secure) {
  const a = new Alert();
  a.title = title;
  a.message = message || "";
  if (secure) a.addSecureTextField(placeholder || "", initial || "");
  else a.addTextField(placeholder || "", initial === undefined || initial === null ? "" : String(initial));
  a.addAction("Сохранить");
  a.addCancelAction("Отмена");
  const i = await a.presentAlert();
  if (i !== 0) return null;
  return a.textFieldValue(0);
}
async function askReason(title) {
  const value = await ask(title, "Причина обязательна — она попадёт в журнал администратора.", "Причина действия");
  if (value === null) return null;
  if (value.trim().length < 3) throw new Error("Причина должна содержать минимум 3 символа.");
  return value.trim();
}
function playerTitle(p) {
  const name = p.display_name || p.username || p.first_name || "Игрок";
  return name + " · " + fmt(p.balance) + " ₽" + (p.is_banned ? " · БАН" : "");
}
async function dashboard() {
  const s = readSession();
  return await rpcWithSession("admin_dashboard_snapshot_v2", {}, s);
}
function htmlEscape(value) {
  return String(value === null || value === undefined ? "—" : value)
    .replace(/&/g, "&amp;").replace(/</g, "&lt;")
    .replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}
function statCard(label, value, note, icon, wide) {
  return '<div class="stat ' + (wide ? 'wide' : '') + '">' +
    '<div class="statTop"><span class="statIcon">' + icon + '</span><span class="statNote">' + note + '</span></div>' +
    '<div class="statValue">' + htmlEscape(value) + '</div><div class="statLabel">' + label + '</div></div>';
}
async function showDashboard(d) {
  const online = Number(d.online_players || 0);
  const html = `<!DOCTYPE html><html lang="ru"><head>
  <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
  <meta charset="utf-8"><style>
  *{box-sizing:border-box} :root{color-scheme:dark}
  body{margin:0;background:#101114;color:#f7f8fb;font-family:-apple-system,BlinkMacSystemFont,"SF Pro Display",sans-serif}
  .page{padding:30px 22px 38px;max-width:760px;margin:0 auto}
  .top{display:flex;align-items:center;justify-content:space-between;margin:10px 0 34px}
  .brand{font-size:12px;letter-spacing:2.4px;color:#8f98aa;font-weight:800}
  .live{display:flex;align-items:center;gap:7px;background:#1d2b24;color:#75dfa1;padding:8px 11px;border-radius:20px;font-size:11px;font-weight:700}
  .dot{width:7px;height:7px;border-radius:50%;background:#48d889;box-shadow:0 0 10px #48d889}
  h1{font-size:34px;line-height:1.05;letter-spacing:-1.2px;margin:0 0 9px;font-weight:850}
  .sub{font-size:15px;color:#9da4b2;margin-bottom:27px}
  .section{font-size:13px;font-weight:800;letter-spacing:.7px;color:#aab1bf;margin:26px 0 12px;text-transform:uppercase}
  .grid{display:grid;grid-template-columns:1fr 1fr;gap:11px}
  .stat{background:#202228;border:1px solid #2b2e37;border-radius:20px;padding:17px 16px;min-height:130px;overflow:hidden}
  .stat.wide{grid-column:span 2;min-height:118px}
  .statTop{display:flex;justify-content:space-between;align-items:center;margin-bottom:14px}
  .statIcon{width:32px;height:32px;border-radius:11px;background:#30333b;display:flex;align-items:center;justify-content:center;font-size:16px}
  .statNote{font-size:10px;color:#7f899b;font-weight:650}
  .statValue{font-size:27px;font-weight:850;letter-spacing:-.7px;line-height:1.1;overflow-wrap:anywhere}
  .wide .statValue{font-size:31px}
  .statLabel{font-size:12px;color:#a0a7b5;margin-top:7px}
  .onlineValue{color:#65df9a}
  .menu{display:grid;grid-template-columns:1fr 1fr;gap:10px}
  .tile{background:#202228;border:1px solid #2b2e37;border-radius:16px;padding:16px 14px;min-height:76px}
  .tileIcon{font-size:19px;margin-bottom:8px}.tileName{font-size:13px;font-weight:750}.tileDesc{font-size:10px;color:#929aaa;margin-top:4px}
  .footer{margin-top:24px;padding:15px 16px;border-radius:15px;background:#191b20;color:#8992a2;font-size:11px;line-height:1.45}
  .footer b{color:#dfe3eb}
  @media(min-width:600px){.page{padding:42px 32px}.grid{grid-template-columns:repeat(4,1fr)}.stat.wide{grid-column:span 2}.menu{grid-template-columns:repeat(3,1fr)}}
  </style></head><body><main class="page">
  <div class="top"><div class="brand">RAYON ADMIN</div><div class="live"><span class="dot"></span> СИСТЕМА АКТИВНА</div></div>
  <h1>Панель управления</h1><div class="sub">Район за рубль · Общая статистика проекта</div>
  <div class="section">Игровая статистика</div><div class="grid">
  ${statCard("Всего зарегистрировано",fmt(d.total_players),"ВСЕ АККАУНТЫ","👥",false)}
  ${statCard("Сейчас в игре",fmt(online),"ОНЛАЙН · 90 СЕК.","🟢",false)}
  ${statCard("Активны за 24 часа",fmt(d.active_24h),"ЗА ПОСЛЕДНИЕ СУТКИ","⚡",false)}
  ${statCard("Новые сегодня",fmt(d.new_today),"СЕГОДНЯ","✨",false)}
  ${statCard("Общий заработок игроков",fmt(d.lifetime_earned)+" ₽","ЗА ВСЁ ВРЕМЯ ИГРЫ","💰",true)}
  ${statCard("Деньги на балансах",fmt(d.total_balance)+" ₽","СУММА БАЛАНСОВ","🏦",true)}
  </div>
  <div class="section">Активность и рынок</div><div class="grid">
  ${statCard("Новых за 7 дней",fmt(d.new_7d),"НЕДЕЛЬНЫЙ РОСТ","📈",false)}
  ${statCard("Операций сегодня",fmt(d.transactions_today),"ТРАНЗАКЦИИ","🧾",false)}
  ${statCard("Автомобилей",fmt(d.cars_total),"У ИГРОКОВ","🚘",false)}
  ${statCard("Объявления",fmt(d.active_listings),"АКТИВНЫЕ","🏷️",false)}
  ${statCard("Завершено сделок",fmt(d.completed_trades),"АВТОРЫНОК","🤝",false)}
  ${statCard("Заблокировано",fmt(d.banned_players),"АККАУНТЫ","🛡️",false)}
  </div>
  <div class="section">Управление проектом</div><div class="menu">
  <div class="tile"><div class="tileIcon">👤</div><div class="tileName">Игроки</div><div class="tileDesc">Профили, баланс, блокировки</div></div>
  <div class="tile"><div class="tileIcon">🪙</div><div class="tileName">Экономика</div><div class="tileDesc">Каталоги и награды</div></div>
  <div class="tile"><div class="tileIcon">⚙️</div><div class="tileName">Настройки</div><div class="tileDesc">Глобальные параметры</div></div>
  <div class="tile"><div class="tileIcon">🚗</div><div class="tileName">Авторынок</div><div class="tileDesc">Объявления и сделки</div></div>
  <div class="tile"><div class="tileIcon">📣</div><div class="tileName">Уведомления</div><div class="tileDesc">Рассылка игрокам</div></div>
  <div class="tile"><div class="tileIcon">📋</div><div class="tileName">Журнал</div><div class="tileDesc">История действий</div></div>
  </div>
  <div class="footer"><b>Показатели обновлены при открытии панели.</b><br>Чтобы перейти к инструментам управления, закрой это окно — откроется меню действий администратора.</div>
  </main></body></html>`;
  const web = new WebView();
  await web.loadHTML(html);
  await web.present(true);
}
async function playersScreen() {
  const query = await ask("Игроки", "Можно искать по нику, имени или UUID. Оставь пустым, чтобы показать всех.", "Поиск игрока");
  if (query === null) return;
  const result = await rpc("admin_list_players", {p_query:query.trim() || null,p_limit:100,p_offset:0});
  const items = result.items || [];
  if (!items.length) { await showMessage("Игроки","Ничего не найдено."); return; }
  const labels = items.map(playerTitle);
  const index = await choose("Список игроков", "Найдено: " + items.length, labels);
  if (index < 0) return;
  await playerScreen(items[index]);
}
async function playerScreen(player) {
  while (true) {
    const d = await rpc("admin_player_detail", {p_target_user:player.id});
    const p = d.profile || {};
    const st = d.state || {};
    const name = p.display_name || p.username || p.first_name || "Игрок";
    const ban = d.ban && !d.ban.revoked_at && (!d.ban.banned_until || new Date(d.ban.banned_until) > new Date());
    const tx = (d.transactions || []).slice(0,8).map(function(x) {
      return (x.kind || "операция") + ": " + (Number(x.amount) > 0 ? "+" : "") + fmt(x.amount) + " ₽";
    }).join("\n");
    const carLines = (d.cars || []).map(function(c) { return (c.model_name || c.model_id) + " · " + c.condition + "%"; }).join("\n");
    const msg =
      name + (p.username ? "  @" + p.username : "") + "\n" +
      "UUID: " + player.id + "\n" +
      "Регистрация: " + (p.created_at ? new Date(p.created_at).toLocaleDateString("ru-RU") : "—") + "\n" +
      "Последний вход: " + (p.last_seen ? new Date(p.last_seen).toLocaleString("ru-RU") : "—") + "\n\n" +
      "Баланс: " + fmt(st.balance) + " ₽\n" +
      "Опыт: " + fmt(st.xp) + "\n" +
      "Заработано всего: " + fmt(st.lifetime_earned) + " ₽\n" +
      "Потрачено на материалы: " + fmt(st.materials_spent) + " ₽\n" +
      "Автомобилей: " + (d.cars || []).length + "\n" +
      "Статус: " + (ban ? "ЗАБЛОКИРОВАН" : "Активен") +
      (ban && d.ban.banned_until ? "\nДо: " + new Date(d.ban.banned_until).toLocaleString("ru-RU") : "") +
      "\n\nПоследние операции:\n" + (tx || "Нет операций") +
      "\n\nАвтомобили:\n" + (carLines || "Нет автомобилей");
    const actions = ["Изменить баланс","Отправить уведомление",ban ? "Снять блокировку" : "Заблокировать игрока","Обновить карточку","Назад"];
    const i = await choose("Игрок · " + name,msg,actions);
    if (i < 0 || i === 4) return;
    if (i === 0) {
      const amountText = await ask("Изменить баланс","Положительное число начисляет деньги, отрицательное списывает.","Например: 50000 или -10000");
      if (amountText === null) continue;
      const amount = Number(amountText.replace(/\s/g,""));
      if (!Number.isSafeInteger(amount) || amount === 0) throw new Error("Введи целое ненулевое число.");
      const reason = await askReason("Причина изменения баланса");
      if (!reason) continue;
      const s = readSession();
      const result = await rpc("admin_adjust_balance",{
        p_admin_user:s.user.id,p_target_user:player.id,p_amount:amount,p_reason:reason,p_request_id:makeId()
      });
      await showMessage("Баланс изменён","Новый баланс: " + fmt(result.balance) + " ₽");
    } else if (i === 1) {
      await notificationScreen(player.id);
    } else if (i === 2 && ban) {
      const reason = await askReason("Снять блокировку");
      if (!reason) continue;
      await rpc("admin_revoke_ban",{p_target_user:player.id,p_reason:reason});
      await showMessage("Готово","Блокировка снята.");
    } else if (i === 2 && !ban) {
      const reason = await askReason("Причина блокировки");
      if (!reason) continue;
      const daysText = await ask("Срок блокировки","Введи количество дней. Оставь пустым для бессрочной блокировки.","Например: 7");
      if (daysText === null) continue;
      let until = null;
      if (daysText.trim()) {
        const days = Number(daysText);
        if (!Number.isInteger(days) || days < 1 || days > 3650) throw new Error("Срок — целое число от 1 до 3650 дней.");
        until = new Date(Date.now() + days * 86400000).toISOString();
      }
      await rpc("admin_set_ban",{p_target_user:player.id,p_reason:reason,p_banned_until:until});
      await showMessage("Готово",until ? "Игрок заблокирован на " + daysText + " дн." : "Игрок заблокирован бессрочно.");
    }
  }
}
async function catalogScreen() {
  const index = await choose("Экономика","Выбери игровой каталог для редактирования.",CATALOGS.map(function(x){return x[1];}));
  if (index < 0) return;
  const key = CATALOGS[index][0];
  const result = await rpc("admin_get_catalog",{p_catalog:key});
  const items = result.items || [];
  if (!items.length) { await showMessage("Каталог","В этом разделе пока нет записей."); return; }
  const labels = items.map(function(x) {
    const id = x.id !== undefined ? x.id : (x.level !== undefined ? "Ур. " + x.level : (x.day !== undefined ? "День " + x.day : "Серия " + x.streak));
    const name = x.name || x.label || x.description || "";
    const price = x.price !== undefined ? " · " + fmt(x.price) + " ₽" :
      (x.cost !== undefined ? " · " + fmt(x.cost) + " ₽" :
      (x.reward !== undefined ? " · награда " + fmt(x.reward) + " ₽" :
      (x.money !== undefined ? " · " + fmt(x.money) + " ₽" : "")));
    return String(id) + " · " + name + price;
  });
  const selected = await choose(CATALOGS[index][1],"Записей: " + items.length + ". Выбери запись для изменения.",labels);
  if (selected < 0) return;
  await catalogItemScreen(key,items[selected]);
}
async function catalogItemScreen(key,item) {
  const id = item.id !== undefined ? String(item.id) : String(item.level !== undefined ? item.level : (item.day !== undefined ? item.day : item.streak));
  const fields = FIELDS[key] || [];
  while (true) {
    const summary = JSON.stringify(item,null,2);
    const options = fields.map(function(f) {
      let value = item[f[0]];
      if (value === null || value === undefined) value = "null";
      else if (typeof value === "object") value = JSON.stringify(value);
      return f[1] + ": " + String(value);
    });
    const index = await choose("Запись " + id,summary,options);
    if (index < 0) return;
    const field = fields[index];
    const old = item[field[0]];
    const initial = old === null || old === undefined ? "" : (typeof old === "object" ? JSON.stringify(old) : String(old));
    const raw = await ask(field[1],"Текущее значение: " + initial + "\nВведи новое значение.", "Новое значение",initial);
    if (raw === null) continue;
    let value;
    if (field[2] === "number") {
      value = Number(raw.replace(/\s/g,""));
      if (!Number.isFinite(value) || !Number.isSafeInteger(value)) throw new Error("Нужно целое число.");
    } else if (field[2] === "boolean") {
      const v = raw.trim().toLowerCase();
      if (v !== "true" && v !== "false") throw new Error("Введи true или false.");
      value = v === "true";
    } else if (field[2] === "json") {
      value = raw.trim() ? parseJSON(raw) : null;
      if (raw.trim() && value === null) throw new Error("Некорректный JSON.");
    } else if (field[2] === "nullableText") {
      value = raw.trim() ? raw.trim() : null;
    } else {
      value = raw;
    }
    const reason = await askReason("Причина изменения каталога");
    if (!reason) continue;
    const values = {};
    values[field[0]] = value;
    const result = await rpc("admin_update_catalog",{
      p_catalog:key,p_id:id,p_values:values,p_reason:reason,p_request_id:makeId()
    });
    item = result.item || item;
    await showMessage("Сохранено","Изменение записано на сервер. Игра получает новые значения из Supabase.");
  }
}
async function configScreen() {
  const result = await rpc("admin_get_config",{});
  const items = result.items || [];
  const labels = {
    start_balance:"Стартовый баланс (новые игроки)",
    market_commission:"Комиссия авторынка",
    rent_cap_hours:"Лимит часов аренды",
    rent_cap_payments:"Лимит платежей аренды"
  };
  const index = await choose("Общие настройки экономики",
    "Эти параметры влияют на глобальную экономику. Стартовый баланс меняется только для новых аккаунтов.",
    items.map(function(x) {
      let value = x.value;
      if (x.key === "market_commission") value = (Number(value) * 100) + "%";
      else value = fmt(value);
      return (labels[x.key] || x.key) + " · " + value;
    }));
  if (index < 0) return;
  const item = items[index];
  const initial = item.key === "market_commission" ? String(Number(item.value) * 100) : String(item.value);
  const raw = await ask(labels[item.key] || item.key,
    item.key === "market_commission" ? "Введи процент комиссии от 0 до 50. Например 5 = 5%." :
    "Введи новое целое значение.", "Новое значение", initial);
  if (raw === null) return;
  let value = Number(raw.replace(",", ".").replace(/\s/g,""));
  if (!Number.isFinite(value)) throw new Error("Введи корректное число.");
  if (item.key === "market_commission") value = value / 100;
  else if (!Number.isSafeInteger(value)) throw new Error("Для этого параметра нужно целое число.");
  const reason = await askReason("Причина изменения настройки");
  if (!reason) return;
  await rpc("admin_update_config",{
    p_key:item.key,p_value:value,p_reason:reason,p_request_id:makeId()
  });
  await showMessage("Настройка сохранена",
    item.key === "market_commission" ? "Новая комиссия: " + (value * 100) + "%" :
    "Новое значение: " + fmt(value));
}
async function marketScreen() {
  const data = await rpc("admin_market_overview",{p_limit:50});
  const listings = data.active_listings || [];
  const trades = data.recent_trades || [];
  const choice = await choose("Авторынок",
    "Активных объявлений: " + listings.length + "\nПоследних сделок: " + trades.length +
    "\n\nПоследние сделки:\n" + trades.slice(0,8).map(function(t) {
      return (t.car_name || "Авто") + " · " + fmt(t.price) + " ₽ · " + t.seller_name + " → " + t.buyer_name;
    }).join("\n"),
    ["Открытые объявления","Обновить","Назад"]);
  if (choice !== 0) return;
  if (!listings.length) { await showMessage("Авторынок","Активных объявлений нет."); return; }
  const index = await choose("Открытые объявления","Выбери объявление для снятия с рынка.",listings.map(function(x) {
    return (x.car_name || "Авто") + " · " + fmt(x.price) + " ₽ · " + x.seller_name;
  }));
  if (index < 0) return;
  const listing = listings[index];
  const confirm = await choose("Снять объявление?",
    (listing.car_name || "Авто") + "\nЦена: " + fmt(listing.price) + " ₽\nПродавец: " + listing.seller_name,
    ["Снять с рынка","Отмена"]);
  if (confirm !== 0) return;
  const reason = await askReason("Причина снятия объявления");
  if (!reason) return;
  await rpc("admin_close_listing",{p_listing_id:listing.id,p_reason:reason});
  await showMessage("Готово","Объявление снято с авторынка.");
}
async function notificationScreen(targetUser) {
  const title = await ask("Новое уведомление","Заголовок сообщения","Заголовок");
  if (title === null) return;
  const body = await ask("Текст уведомления","Сообщение появится в телефоне игрока.","Текст сообщения");
  if (body === null) return;
  const kind = await ask("Тип уведомления","Например: info, reward, warning, event.","info","info");
  if (kind === null) return;
  const target = targetUser || null;
  if (!target) {
    const confirm = await choose("Подтвердить рассылку","Сообщение будет отправлено всем игрокам. Продолжить?",["Отправить всем","Отмена"]);
    if (confirm !== 0) return;
  }
  const result = await rpc("admin_send_notification",{
    p_kind:kind.trim() || "info",p_title:title,p_body:body,p_target_user:target
  });
  await showMessage("Уведомление отправлено",target ? "Сообщение отправлено выбранному игроку." : "Получателей: " + fmt(result.sent));
}
async function auditScreen() {
  const data = await rpc("admin_list_audit",{p_limit:50,p_offset:0});
  const items = data.items || [];
  if (!items.length) { await showMessage("Журнал","Записей пока нет."); return; }
  const lines = items.slice(0,25).map(function(x) {
    const date = x.created_at ? new Date(x.created_at).toLocaleString("ru-RU") : "";
    return date + "\n" + x.action + " · " + (x.admin_name || "Администратор") +
      (x.target_name ? " → " + x.target_name : "") +
      (x.reason ? "\nПричина: " + x.reason : "");
  });
  await showMessage("Журнал действий",lines.join("\n\n──────────\n\n"));
}
async function main() {
  try {
    const s = await ensureSession();
    if (!s) return;
    while (true) {
      const stats = await dashboard();
      await showDashboard(stats);
      const i = await choose("Управление","Выбери инструмент администратора.",
        ["Игроки","Экономика и каталоги","Общие настройки экономики","Авторынок","Рассылка уведомлений","Журнал действий","Обновить статистику","Выйти из аккаунта"]);
      if (i < 0) break;
      if (i === 0) await playersScreen();
      else if (i === 1) await catalogScreen();
      else if (i === 2) await configScreen();
      else if (i === 3) await marketScreen();
      else if (i === 4) await notificationScreen(null);
      else if (i === 5) await auditScreen();
      else if (i === 6) continue;
      else if (i === 7) { clearSession(); await showMessage("Выход","Сессия удалена с устройства."); break; }
    }
  } catch (e) {
    await showMessage("RAYON ADMIN · Ошибка",e.message || String(e));
  }
}
await main();
Script.complete();
