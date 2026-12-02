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
  const html = `<!DOCTYPE html><html lang="ru"><head>
  <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
  <meta charset="utf-8"><style>
  *{box-sizing:border-box}
  :root{color-scheme:dark}
  body{margin:0;background:#09111f;color:#e8f0ff;font-family:-apple-system,BlinkMacSystemFont,sans-serif;padding:22px 17px 30px}
  .top{display:flex;align-items:center;justify-content:space-between;margin-bottom:28px}
  .brand{display:flex;align-items:center;gap:11px;min-width:0}
  .logo{width:43px;height:43px;border-radius:14px;background:linear-gradient(145deg,#2879ed,#17419a);display:flex;align-items:center;justify-content:center;font-size:21px;font-weight:800;flex-shrink:0}
  .brandName{font-size:15px;font-weight:850;letter-spacing:.2px}
  .muted{color:#8193b2;font-size:12px;margin-top:3px}
  .owner{background:#12345b;color:#75b5ff;padding:7px 11px;border-radius:20px;font-size:11px;font-weight:700}
  h1{font-size:27px;margin:0 0 7px;font-weight:850;letter-spacing:-.6px}
  .sub{color:#8193b2;font-size:13px;margin-bottom:23px}
  .grid{display:grid;grid-template-columns:1fr 1fr;gap:12px}
  .card{background:linear-gradient(145deg,#15243b,#101b2e);border:1px solid #203653;border-radius:19px;padding:16px;min-height:132px;min-width:0;overflow:hidden}
  .ico{font-size:20px;margin-bottom:13px}
  .value{font-size:25px;font-weight:800;letter-spacing:-.7px;line-height:1.15;overflow-wrap:anywhere}
  .label{font-size:12px;color:#91a4c2;margin-top:7px;line-height:1.35}
  .section{font-size:16px;font-weight:750;margin:27px 0 13px}
  .menu{background:#111f33;border:1px solid #203653;border-radius:16px;overflow:hidden}
  .item{padding:17px;display:flex;align-items:center;justify-content:space-between;border-bottom:1px solid #20304a;color:#dce8fa;font-size:14px}
  .item:last-child{border:0}
  .arrow{color:#65a5ff;font-size:19px}
  .panel{background:#111f33;border:1px solid #203653;border-radius:18px;padding:17px;margin-top:20px}
  .status{font-size:12px;color:#8da4c5;margin-top:10px;line-height:1.5}
  .button{width:100%;padding:14px;border:0;border-radius:13px;background:#1e65ce;color:white;font-size:14px;font-weight:750;margin-top:13px}
  @media(min-width:600px){body{padding:30px 28px}.grid{grid-template-columns:repeat(2,minmax(0,1fr))}}
  </style></head><body>
  <div class="top">
   <div class="brand"><div class="logo">R</div><div><div class="brandName">RAYON ADMIN</div><div class="muted">Панель управления</div></div></div>
   <div class="owner">OWNER</div>
  </div>
  <h1>Главная</h1><div class="sub">Общая статистика проекта</div>
  <div class="grid">
   <div class="card"><div class="ico">👥</div><div class="value">${fmt(d.total_players)}</div><div class="label">Всего игроков</div></div>
   <div class="card"><div class="ico">💰</div><div class="value">${fmt(d.total_balance)} ₽</div><div class="label">Общий баланс</div></div>
   <div class="card"><div class="ico">📈</div><div class="value">${fmt(d.lifetime_earned)} ₽</div><div class="label">Заработано за всё время</div></div>
   <div class="card"><div class="ico">🟢</div><div class="value">${fmt(d.online_players)}</div><div class="label">Сейчас онлайн</div></div>
   <div class="card"><div class="ico">⚡</div><div class="value">${fmt(d.active_24h)}</div><div class="label">Активны за 24 часа</div></div>
   <div class="card"><div class="ico">🚗</div><div class="value">${fmt(d.cars_total)}</div><div class="label">Всего автомобилей</div></div>
   <div class="card"><div class="ico">🏷️</div><div class="value">${fmt(d.active_listings)}</div><div class="label">Активные объявления</div></div>
   <div class="card"><div class="ico">🤝</div><div class="value">${fmt(d.completed_trades)}</div><div class="label">Завершённые сделки</div></div>
   <div class="card"><div class="ico">📅</div><div class="value">${fmt(d.new_today)}</div><div class="label">Новые игроки сегодня</div></div>
   <div class="card"><div class="ico">🛡️</div><div class="value">${fmt(d.banned_players)}</div><div class="label">Заблокировано игроков</div></div>
  </div>
  <div class="section">Управление</div>
  <div class="menu">
   <div class="item"><span>Игроки</span><span class="arrow">›</span></div>
   <div class="item"><span>Экономика и каталоги</span><span class="arrow">›</span></div>
   <div class="item"><span>Общие настройки экономики</span><span class="arrow">›</span></div>
   <div class="item"><span>Авторынок</span><span class="arrow">›</span></div>
   <div class="item"><span>Рассылка уведомлений</span><span class="arrow">›</span></div>
   <div class="item"><span>Журнал действий</span><span class="arrow">›</span></div>
  </div>
  <div class="panel"><b>Состояние панели</b><div class="status">Статистика загружается из Supabase при открытии панели.</div>
   <button class="button" onclick="window.close()">Перейти к управлению</button>
  </div>
  </body></html>`;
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
