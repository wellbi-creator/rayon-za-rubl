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
async function showDashboard(d, session) {
  const html = "<!doctype html><html lang=\"ru\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no\">\n<style>\n*{box-sizing:border-box}body{margin:0;background:#09111f;color:#e8f0ff;font-family:-apple-system,BlinkMacSystemFont,sans-serif;padding:22px 17px 40px}\n.top{display:flex;align-items:center;justify-content:space-between;margin-bottom:28px}.brand{display:flex;align-items:center;gap:11px}.logo{width:43px;height:43px;border-radius:14px;background:linear-gradient(145deg,#2879ed,#17419a);display:flex;align-items:center;justify-content:center;font-size:21px;font-weight:800}.brandName{font-size:15px;font-weight:850}.muted,.sub{color:#8193b2;font-size:12px;margin-top:3px}.owner{background:#12345b;color:#75b5ff;padding:7px 11px;border-radius:20px;font-size:11px;font-weight:700}\nh1{font-size:27px;margin:0 0 7px;font-weight:850;letter-spacing:-.6px}h2{font-size:19px;margin:0 0 7px}.sub{font-size:13px;margin:0 0 23px}.section{font-size:16px;font-weight:750;margin:27px 0 13px}\n.grid{display:grid;grid-template-columns:1fr 1fr;gap:12px}.card{background:linear-gradient(145deg,#15243b,#101b2e);border:1px solid #203653;border-radius:19px;padding:16px;min-height:132px;min-width:0;overflow:hidden}.ico{font-size:20px;margin-bottom:13px}.value{font-size:25px;font-weight:800;letter-spacing:-.7px;line-height:1.15;overflow-wrap:anywhere}.label{font-size:12px;color:#91a4c2;margin-top:7px;line-height:1.35}\n.menu{display:grid;grid-template-columns:1fr 1fr;gap:10px}.tile{background:#111f33;border:1px solid #203653;border-radius:16px;padding:16px 13px;min-height:88px;text-align:left;color:#dce8fa;font-size:14px;font-weight:750}.tile span{display:block;font-size:20px;margin-bottom:8px}.panel{background:#111f33;border:1px solid #203653;border-radius:18px;padding:16px;margin-top:15px}.row{display:flex;align-items:center;justify-content:space-between;gap:10px}.btn{border:0;border-radius:12px;padding:13px 15px;background:#1e65ce;color:#fff;font-size:14px;font-weight:750}.btn.secondary{background:#20334f;color:#a9ccff}.btn.danger{background:#542633;color:#ff9baa}.btn.full{width:100%;margin-top:12px}.back{background:#1b2b43;color:#9fc6ff;border:1px solid #2a4262;border-radius:11px;padding:10px 13px;font-size:13px;font-weight:700;margin-bottom:18px}\ninput,select,textarea{width:100%;padding:14px;margin-top:10px;background:#14243a;border:1px solid #2a4262;border-radius:12px;color:#fff;font-size:15px;outline:none}textarea{min-height:100px;resize:vertical}.fieldLabel{font-size:12px;color:#91a4c2;margin-top:14px}.status{font-size:12px;color:#8da4c5;margin-top:12px;line-height:1.5}.player,.listing,.audit{background:#14243a;border:1px solid #263d5c;border-radius:15px;padding:14px;margin-top:11px}.playerHead{display:flex;justify-content:space-between;gap:10px;align-items:center}.playerName{font-size:15px;font-weight:750;overflow-wrap:anywhere}.tag{font-size:10px;font-weight:750;padding:6px 9px;border-radius:20px;background:#123e32;color:#6be0ae;white-space:nowrap}.tag.ban{background:#49232d;color:#ff8798}.miniGrid{display:grid;grid-template-columns:1fr 1fr;gap:9px;margin-top:12px}.mini{background:#0d192a;border-radius:10px;padding:10px}.miniValue{font-size:15px;font-weight:750}.miniLabel{font-size:11px;color:#8193b2;margin-top:4px}.empty{padding:24px 10px;text-align:center;color:#8193b2;font-size:13px;line-height:1.6}.item{padding:15px 0;border-bottom:1px solid #26364d}.item:last-child{border:0}.itemTitle{font-size:14px;font-weight:700}.itemSub{font-size:11px;color:#8193b2;margin-top:5px;line-height:1.4}.actions{display:flex;flex-wrap:wrap;gap:8px;margin-top:12px}.actions .btn{flex:1;min-width:110px}.notice{position:fixed;left:16px;right:16px;bottom:22px;background:#1b2e49;border:1px solid #31527a;color:#eaf2ff;padding:14px 16px;border-radius:13px;box-shadow:0 10px 30px #0008;z-index:10;font-size:13px}.hidden{display:none!important}.small{font-size:11px;color:#8193b2}\n@media(min-width:600px){body{max-width:760px;margin:auto;padding:30px 28px}.grid{grid-template-columns:repeat(2,minmax(0,1fr))}.menu{grid-template-columns:repeat(3,1fr)}}\n.dialogShade{position:fixed;inset:0;background:#020817cc;display:flex;align-items:center;justify-content:center;padding:20px;z-index:100}.dialogCard{width:100%;max-width:440px;background:#111f33;border:1px solid #2b4568;border-radius:20px;padding:20px;box-shadow:0 20px 70px #0009}.dialogTitle{font-size:19px;font-weight:800;margin:0 0 8px}.dialogMessage{font-size:13px;color:#91a4c2;line-height:1.5;white-space:pre-wrap;margin-bottom:12px}.dialogInput{width:100%;min-height:48px;margin:8px 0 0;padding:14px;background:#0d192a;border:1px solid #2a4262;border-radius:12px;color:#fff;font:16px -apple-system,BlinkMacSystemFont,sans-serif;outline:none}.dialogInput:focus{border-color:#4b91ff}.dialogActions{display:flex;gap:9px;margin-top:16px}.dialogActions .btn{flex:1}.dialogError{color:#ff9baa;font-size:12px;margin-top:9px;min-height:16px}</style></head><body>\n<div id=\"app\"></div><div id=\"notice\" class=\"notice hidden\"></div><div id=\"dialogRoot\"></div>\n<script>\nconst TOKEN=__TOKEN__, ADMIN_ID=__ADMIN_ID__;\nlet INITIAL=__INITIAL__;\nconst BASE=\"https://orkyrzwtywwxctqdzhjn.supabase.co\", KEY=\"sb_publishable_3V1fjmd_qSvW1QFcNtYmrw_z-bZqPkX\";\nconst app=document.getElementById(\"app\");\nconst catalogs=[\n {key:\"properties\",name:\"Дома и гаражи\",fields:[[\"name\",\"Название\",\"text\"],[\"price\",\"Цена\",\"number\"],[\"flats\",\"Количество квартир\",\"number\"],[\"rent_per_hour\",\"Аренда в час\",\"number\"],[\"slots\",\"Мест в гараже\",\"number\"]]},\n {key:\"works\",name:\"Ремонтные работы\",fields:[[\"name\",\"Название\",\"text\"],[\"description\",\"Описание\",\"text\"],[\"cost\",\"Стоимость ремонта\",\"number\"],[\"minutes\",\"Время ремонта, мин\",\"number\"],[\"tool\",\"Инструмент\",\"text\"],[\"xp\",\"Опыт\",\"number\"],[\"requires\",\"Предыдущая работа (пусто = нет)\",\"nullableText\"],[\"sort\",\"Порядок\",\"number\"]]},\n {key:\"tools\",name:\"Инструменты\",fields:[[\"name\",\"Название\",\"text\"],[\"category\",\"Категория\",\"text\"],[\"base_price\",\"Базовая цена\",\"number\"]]},\n {key:\"tasks\",name:\"Задания и награды\",fields:[[\"category\",\"Категория\",\"text\"],[\"name\",\"Название\",\"text\"],[\"description\",\"Описание\",\"text\"],[\"metric\",\"Метрика\",\"text\"],[\"target\",\"Цель\",\"number\"],[\"reward\",\"Награда ₽\",\"number\"],[\"xp\",\"Опыт\",\"number\"],[\"enabled\",\"Активно: true/false\",\"boolean\"]]},\n {key:\"cars\",name:\"Автосалон\",fields:[[\"name\",\"Название\",\"text\"],[\"class\",\"Класс\",\"text\"],[\"price\",\"Цена\",\"number\"],[\"hp\",\"Мощность (л.с.)\",\"number\"]]},\n {key:\"business\",name:\"Бизнес\",fields:[[\"name\",\"Название\",\"text\"],[\"cost\",\"Цена открытия\",\"number\"],[\"income_per_hour\",\"Доход в час\",\"number\"],[\"min_level\",\"Мин. уровень\",\"number\"]]},\n {key:\"district\",name:\"Объекты района\",fields:[[\"name\",\"Название\",\"text\"],[\"cost\",\"Стоимость\",\"number\"],[\"minutes\",\"Время, мин\",\"number\"],[\"rep\",\"Репутация\",\"number\"],[\"xp\",\"Опыт\",\"number\"],[\"min_level\",\"Мин. уровень\",\"number\"]]},\n {key:\"rep_levels\",name:\"Репутация\",fields:[[\"name\",\"Название уровня\",\"text\"],[\"need\",\"Очки для уровня\",\"number\"],[\"money\",\"Награда ₽\",\"number\"],[\"unlock\",\"Разблокировка JSON\",\"json\"]]},\n {key:\"daily\",name:\"Ежедневные награды\",fields:[[\"label\",\"Подпись награды\",\"text\"],[\"money\",\"Деньги ₽\",\"number\"],[\"xp\",\"Опыт\",\"number\"],[\"tool_up\",\"Улучшить инструмент: true/false\",\"boolean\"],[\"unlock\",\"Разблокировка JSON\",\"json\"]]},\n {key:\"streak_bonus\",name:\"Бонусы серии входов\",fields:[[\"money\",\"Деньги ₽\",\"number\"],[\"unlock\",\"Разблокировка JSON\",\"json\"]]}\n];\nfunction esc(v){return String(v===null||v===undefined?\"\":v).replace(/[&<>\"']/g,c=>({\"&\":\"&amp;\",\"<\":\"&lt;\",\">\":\"&gt;\",'\"':\"&quot;\",\"'\":\"&#39;\"}[c]));}\nfunction num(v){return Number(v||0).toLocaleString(\"ru-RU\");}\nfunction rub(v){return num(v)+\" ₽\";}\nfunction uid(){return \"xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx\".replace(/[xy]/g,c=>{const r=Math.random()*16|0;return(c===\"x\"?r:(r&3|8)).toString(16);});}\nfunction toast(msg){const n=document.getElementById(\"notice\");n.textContent=msg;n.classList.remove(\"hidden\");setTimeout(()=>n.classList.add(\"hidden\"),3200);}\nfunction askDialog(title,message,initial,options){options=options||{};return new Promise(resolve=>{const root=document.getElementById(\"dialogRoot\");const multiline=!!options.multiline;const input=multiline?document.createElement(\"textarea\"):document.createElement(\"input\");input.className=\"dialogInput\";input.value=initial===null||initial===undefined?\"\":String(initial);input.placeholder=options.placeholder||\"Введите значение\";if(!multiline)input.type=options.inputType||\"text\";const shade=document.createElement(\"div\");shade.className=\"dialogShade\";const card=document.createElement(\"div\");card.className=\"dialogCard\";const heading=document.createElement(\"div\");heading.className=\"dialogTitle\";heading.textContent=title||\"RAYON ADMIN\";const msg=document.createElement(\"div\");msg.className=\"dialogMessage\";msg.textContent=message||\"\";const error=document.createElement(\"div\");error.className=\"dialogError\";const actions=document.createElement(\"div\");actions.className=\"dialogActions\";const cancel=document.createElement(\"button\");cancel.className=\"btn secondary\";cancel.textContent=\"Отмена\";const ok=document.createElement(\"button\");ok.className=\"btn\";ok.textContent=options.confirmOnly?\"Подтвердить\":\"Сохранить\";function finish(value){root.innerHTML=\"\";resolve(value);}cancel.onclick=()=>finish(options.confirmOnly?false:null);ok.onclick=()=>{if(options.confirmOnly){finish(true);return;}finish(input.value);};card.append(heading,msg);if(!options.confirmOnly)card.append(input);card.append(error,actions);actions.append(cancel,ok);shade.append(card);root.innerHTML=\"\";root.append(shade);if(!options.confirmOnly){setTimeout(()=>{input.focus();if(input.select)input.select();},80);input.addEventListener(\"keydown\",ev=>{if(ev.key===\"Enter\"&&!multiline){ev.preventDefault();ok.click();}if(ev.key===\"Escape\")cancel.click();});}else{ok.focus();}});}\nfunction askConfirm(title,message){return askDialog(title,message,null,{confirmOnly:true});}\nasync function rpc(name,args){const r=await fetch(BASE+\"/rest/v1/rpc/\"+name,{method:\"POST\",headers:{apikey:KEY,Authorization:\"Bearer \"+TOKEN,\"Content-Type\":\"application/json\"},body:JSON.stringify(args||{})});const t=await r.text();let d={};try{d=t?JSON.parse(t):{};}catch(e){d={message:t};}if(!r.ok)throw new Error(d.message||d.details||d.hint||\"Ошибка \"+r.status);return d;}\nfunction shell(title,body){app.innerHTML='<div class=\"top\"><div class=\"brand\"><div class=\"logo\">R</div><div><div class=\"brandName\">RAYON ADMIN</div><div class=\"muted\">Панель управления</div></div></div><div class=\"owner\">OWNER</div></div><button class=\"back\" onclick=\"home()\">← Главная</button><h1>'+esc(title)+'</h1><div class=\"sub\">Управление игрой «Район за рубль»</div>'+body;}\nfunction home(){renderHome(INITIAL);}\nfunction renderHome(d){\n app.innerHTML='<div class=\"top\"><div class=\"brand\"><div class=\"logo\">R</div><div><div class=\"brandName\">RAYON ADMIN</div><div class=\"muted\">Панель управления</div></div></div><div class=\"owner\">OWNER</div></div><h1>Главная</h1><div class=\"sub\">Общая статистика проекта</div><div class=\"grid\">'+\n card(\"👥\",num(d.total_players),\"Всего игроков\")+card(\"💰\",rub(d.total_balance),\"Общий баланс\")+card(\"📈\",rub(d.lifetime_earned),\"Заработано за всё время\")+card(\"🟢\",num(d.online_players),\"Сейчас онлайн\")+card(\"⚡\",num(d.active_24h),\"Активны за 24 часа\")+card(\"🚗\",num(d.cars_total),\"Всего автомобилей\")+card(\"🏷️\",num(d.active_listings),\"Активные объявления\")+card(\"🤝\",num(d.completed_trades),\"Завершённые сделки\")+card(\"📅\",num(d.new_today),\"Новые игроки сегодня\")+card(\"🛡️\",num(d.banned_players),\"Заблокировано игроков\")+\n '</div><div class=\"section\">Управление</div><div class=\"menu\"><button class=\"tile\" onclick=\"showPlayers()\"><span>👥</span>Игроки</button><button class=\"tile\" onclick=\"showCatalogs()\"><span>🪙</span>Экономика и каталоги</button><button class=\"tile\" onclick=\"showConfig()\"><span>⚙️</span>Настройки экономики</button><button class=\"tile\" onclick=\"showMarket()\"><span>🚘</span>Авторынок</button><button class=\"tile\" onclick=\"showNotifications()\"><span>📣</span>Уведомления</button><button class=\"tile\" onclick=\"showAntiCheat()\"><span>🛡️</span>Античит и мониторинг</button><button class=\"tile\" onclick=\"showObjectBuilder()\"><span>🏗️</span>Конструктор объектов</button><button class=\"tile\" onclick=\"showAudit()\"><span>📋</span>Журнал действий</button></div><div class=\"panel\"><div class=\"row\"><b>Состояние панели</b><span class=\"tag\">ONLINE</span></div><div class=\"status\" id=\"updated\">Данные получены из Supabase. Можно управлять игровыми данными.</div><button class=\"btn full\" onclick=\"refreshHome()\">Обновить статистику</button><button class=\"btn secondary full\" onclick=\"logout()\">Выйти из аккаунта</button></div>';\n}\nfunction card(icon,value,label){return '<div class=\"card\"><div class=\"ico\">'+icon+'</div><div class=\"value\">'+esc(value)+'</div><div class=\"label\">'+label+'</div></div>';}\nasync function refreshHome(){try{const d=await rpc(\"admin_dashboard_snapshot_v2\",{});INITIAL=d;renderHome(d);toast(\"Статистика обновлена\");}catch(e){toast(e.message);}}\nasync function showPlayers(){shell(\"Игроки\",'<div class=\"panel\"><b>Поиск игроков</b><input id=\"playerQuery\" placeholder=\"Никнейм, имя или UUID\"><button class=\"btn full\" id=\"searchPlayers\">Найти игроков</button><div class=\"status\" id=\"playerStatus\">Поиск по всем зарегистрированным игрокам.</div></div><div id=\"playerResults\"></div>');document.getElementById(\"searchPlayers\").onclick=loadPlayers;await loadPlayers();}\nasync function loadPlayers(){const q=document.getElementById(\"playerQuery\").value.trim(),st=document.getElementById(\"playerStatus\"),out=document.getElementById(\"playerResults\");st.textContent=\"Загружаем игроков...\";out.innerHTML=\"\";try{const d=await rpc(\"admin_list_players\",{p_query:q||null,p_limit:100,p_offset:0}),items=d.items||[];st.textContent=\"Найдено: \"+items.length;out.innerHTML=items.map(p=>'<div class=\"player\"><div class=\"playerHead\"><div><div class=\"playerName\">'+esc(p.display_name||p.username||p.first_name||\"Игрок\")+'</div><div class=\"small\">'+esc(p.username?\"@\"+p.username:p.id)+'</div></div><span class=\"tag '+(p.is_banned?\"ban\":\"\")+'\">'+(p.is_banned?\"БАН\":\"АКТИВЕН\")+'</span></div><div class=\"miniGrid\"><div class=\"mini\"><div class=\"miniValue\">'+rub(p.balance)+'</div><div class=\"miniLabel\">Баланс</div></div><div class=\"mini\"><div class=\"miniValue\">'+rub(p.lifetime_earned)+'</div><div class=\"miniLabel\">Заработано всего</div></div></div><button class=\"btn full\" data-player=\"'+esc(p.id)+'\">Открыть профиль →</button></div>').join(\"\")||'<div class=\"empty\">Игроки не найдены.</div>';out.querySelectorAll(\"[data-player]\").forEach(b=>b.onclick=()=>openPlayer(b.dataset.player));}catch(e){st.textContent=\"Ошибка: \"+e.message;}}\nasync function openPlayer(id){shell(\"Профиль игрока\",'<div class=\"empty\">Загружаем данные...</div>');try{const d=await rpc(\"admin_player_detail\",{p_target_user:id}),p=d.profile||{},s=d.state||{},ban=d.ban&&!d.ban.revoked_at&&(!d.ban.banned_until||new Date(d.ban.banned_until)>new Date()),name=p.display_name||p.username||p.first_name||\"Игрок\";const tx=(d.transactions||[]).slice(0,12).map(t=>'<div class=\"item\"><div class=\"row\"><b>'+esc(t.kind)+'</b><b>'+((Number(t.amount)>0?\"+\":\"\")+num(t.amount))+' ₽</b></div><div class=\"itemSub\">'+new Date(t.created_at).toLocaleString(\"ru-RU\")+'</div></div>').join(\"\")||'<div class=\"empty\">Операций пока нет.</div>';const cars=(d.cars||[]).map(c=>'<div class=\"item\">'+esc(c.model_name||c.model_id)+' · '+esc(c.condition)+'%</div>').join(\"\")||'<div class=\"empty\">Автомобилей нет.</div>';app.innerHTML='<div class=\"top\"><div class=\"brand\"><div class=\"logo\">R</div><div><div class=\"brandName\">RAYON ADMIN</div><div class=\"muted\">Панель управления</div></div></div><div class=\"owner\">OWNER</div></div><button class=\"back\" onclick=\"showPlayers()\">← К списку игроков</button><h1>'+esc(name)+'</h1><div class=\"sub\">'+esc(p.username?\"@\"+p.username:\"Профиль игрока\")+'</div><div class=\"panel\"><div class=\"row\"><b>Статус аккаунта</b><span class=\"tag '+(ban?\"ban\":\"\")+'\">'+(ban?\"ЗАБЛОКИРОВАН\":\"АКТИВЕН\")+'</span></div><div class=\"itemSub\">UUID: '+esc(id)+'</div><div class=\"itemSub\">Регистрация: '+(p.created_at?new Date(p.created_at).toLocaleString(\"ru-RU\"):\"—\")+'</div><div class=\"itemSub\">Последняя активность: '+(p.last_seen?new Date(p.last_seen).toLocaleString(\"ru-RU\"):\"—\")+'</div></div><div class=\"grid\" style=\"margin-top:12px\">'+card(\"💰\",rub(s.balance),\"Баланс\")+card(\"📈\",rub(s.lifetime_earned),\"Заработано всего\")+card(\"⭐\",num(s.xp),\"Опыт\")+card(\"🧱\",num(s.materials_spent),\"Потрачено материалов\")+'</div><div class=\"panel\"><b>Действия с игроком</b><button class=\"btn full\" id=\"balanceBtn\">Изменить баланс</button><button class=\"btn secondary full\" id=\"xpBtn\">Изменить опыт</button><button class=\"btn secondary full\" id=\"notifyBtn\">Отправить уведомление</button><button class=\"btn '+(ban?\"secondary\":\"danger\")+' full\" id=\"banBtn\">'+(ban?\"Снять блокировку\":\"Заблокировать игрока\")+'</button></div><div class=\"section\">Последние операции</div><div class=\"panel\">'+tx+'</div><div class=\"section\">Автомобили</div><div class=\"panel\">'+cars+'</div>';document.getElementById(\"balanceBtn\").onclick=()=>adjustBalance(id);document.getElementById(\"xpBtn\").onclick=()=>adjustXP(id,s.xp);document.getElementById(\"notifyBtn\").onclick=()=>sendNotification(id);document.getElementById(\"banBtn\").onclick=()=>toggleBan(id,!!ban);}catch(e){shell(\"Ошибка профиля\",'<div class=\"panel\">'+esc(e.message)+'</div>');}}\nasync function adjustBalance(id){const raw=await askDialog(\"Изменить баланс\",\"Положительное число начисляет деньги, отрицательное списывает.\",\"50000\");if(raw===null)return;const amount=Number(String(raw).replace(/\\s/g,\"\"));if(!Number.isSafeInteger(amount)||!amount){toast(\"Введи целое ненулевое число\");return;}const reason=await askDialog(\"Причина изменения баланса\",\"Причина попадёт в журнал администратора.\",\"Корректировка администратором\");if(reason===null||reason.trim().length<3){toast(\"Укажи причину минимум из 3 символов\");return;}if(!await askConfirm(\"Подтверждение\",(amount>0?\"Начислить \":\"Списать \")+rub(Math.abs(amount))+\"?\"))return;try{const d=await rpc(\"admin_adjust_balance\",{p_admin_user:ADMIN_ID,p_target_user:id,p_amount:amount,p_reason:reason.trim(),p_request_id:uid()});toast(\"Баланс изменён: \"+rub(d.balance));await openPlayer(id);}catch(e){toast(\"Не удалось изменить баланс: \"+e.message);}}\nasync function adjustXP(id,current){const raw=await askDialog(\"Изменить опыт\",\"Введи новое целое количество XP (0 или больше).\",String(Number(current||0)));if(raw===null)return;const value=Number(String(raw).replace(/\\s/g,\"\"));if(!Number.isSafeInteger(value)||value<0){toast(\"Некорректное значение опыта\");return;}const reason=await askDialog(\"Причина изменения опыта\",\"Причина попадёт в журнал администратора.\",\"Корректировка администратором\");if(reason===null||reason.trim().length<3){toast(\"Укажи причину минимум из 3 символов\");return;}if(!await askConfirm(\"Подтверждение\",\"Установить игроку \"+num(value)+\" опыта?\"))return;try{const d=await rpc(\"admin_adjust_xp\",{p_target_user:id,p_xp:value,p_reason:reason.trim(),p_request_id:uid()});toast(\"Опыт обновлён: \"+num(d.xp));await openPlayer(id);}catch(e){toast(\"Не удалось изменить опыт: \"+e.message);}}\nasync function toggleBan(id,isBanned){const reason=await askDialog(isBanned?\"Снять блокировку\":\"Заблокировать игрока\",\"Укажи причину действия.\",\"Нарушение правил\");if(reason===null||reason.trim().length<3){toast(\"Укажи причину минимум из 3 символов\");return;}try{if(isBanned){if(!await askConfirm(\"Подтверждение\",\"Снять блокировку с игрока?\"))return;await rpc(\"admin_revoke_ban\",{p_target_user:id,p_reason:reason.trim()});}else{const days=await askDialog(\"Срок блокировки\",\"Количество дней. Оставь пустым для бессрочной блокировки.\",\"7\");if(days===null)return;let until=null;if(days.trim()){const n=Number(days);if(!Number.isInteger(n)||n<1||n>3650){toast(\"Срок от 1 до 3650 дней\");return;}until=new Date(Date.now()+n*86400000).toISOString();}if(!await askConfirm(\"Подтверждение\",until?\"Заблокировать игрока на \"+days+\" дней?\":\"Заблокировать игрока бессрочно?\"))return;await rpc(\"admin_set_ban\",{p_target_user:id,p_reason:reason.trim(),p_banned_until:until});}toast(\"Статус блокировки обновлён\");await openPlayer(id);}catch(e){toast(e.message);}}\nasync function showCatalogs(){shell(\"Экономика и каталоги\",'<div class=\"menu\">'+catalogs.map(c=>'<button class=\"tile\" data-catalog=\"'+c.key+'\"><span>🧰</span>'+c.name+'</button>').join(\"\")+'</div>');app.querySelectorAll(\"[data-catalog]\").forEach(b=>b.onclick=()=>showCatalog(b.dataset.catalog));}\nasync function showCatalog(key){const cat=catalogs.find(c=>c.key===key);shell(cat.name,'<div class=\"status\">Загружаем каталог...</div><div id=\"catalogItems\"></div>');try{const d=await rpc(\"admin_get_catalog\",{p_catalog:key}),items=d.items||[],out=document.getElementById(\"catalogItems\");out.innerHTML=items.map((x,i)=>{const id=x.id!==undefined?x.id:(x.level!==undefined?\"Уровень \"+x.level:(x.day!==undefined?\"День \"+x.day:\"Серия \"+x.streak));const title=x.name||x.label||x.description||id;const price=x.price!==undefined?rub(x.price):x.cost!==undefined?rub(x.cost):x.reward!==undefined?rub(x.reward):x.money!==undefined?rub(x.money):\"\";return '<button class=\"player\" style=\"width:100%;text-align:left;color:inherit\" data-index=\"'+i+'\"><div class=\"row\"><b>'+esc(title)+'</b><span class=\"arrow\">›</span></div><div class=\"itemSub\">'+esc(id)+' · '+esc(price)+'</div></button>';}).join(\"\")||'<div class=\"empty\">В каталоге пока нет записей.</div>';out.querySelectorAll(\"[data-index]\").forEach(b=>b.onclick=()=>editCatalog(key,items[Number(b.dataset.index)]));}catch(e){document.getElementById(\"catalogItems\").textContent=\"Ошибка: \"+e.message;}}\nasync function editCatalog(key,item){const cat=catalogs.find(c=>c.key===key),id=String(item.id!==undefined?item.id:(item.level!==undefined?item.level:(item.day!==undefined?item.day:item.streak))),values={};for(const f of cat.fields){let old=item[f[0]],initial=old===null||old===undefined?\"\":typeof old===\"object\"?JSON.stringify(old):String(old);let raw=await askDialog(f[1],\"Текущее значение: \"+initial+\"\\nВведи новое значение. Нажми «Отмена», чтобы пропустить поле.\",initial,{multiline:f[2]===\"json\"||f[2]===\"nullableText\"||f[2]===\"text\"&&initial.length>80});if(raw===null)continue;let v=raw;if(f[2]===\"number\"){v=Number(raw.replace(/\\s/g,\"\"));if(!Number.isSafeInteger(v)){toast(\"Поле «\"+f[1]+\"» должно быть целым числом\");return;}}else if(f[2]===\"boolean\"){if(![\"true\",\"false\"].includes(raw.trim().toLowerCase())){toast(\"Введи true или false\");return;}v=raw.trim().toLowerCase()===\"true\";}else if(f[2]===\"json\"){try{v=raw.trim()?JSON.parse(raw):null;}catch(e){toast(\"Некорректный JSON\");return;}}else if(f[2]===\"nullableText\"){v=raw.trim()?raw.trim():null;}if(JSON.stringify(v)!==JSON.stringify(old))values[f[0]]=v;}if(!Object.keys(values).length){toast(\"Нет изменений\");return;}const reason=await askDialog(\"Причина изменения каталога\",\"Причина попадёт в журнал администратора.\",\"Балансировка игровой экономики\");if(reason===null||reason.trim().length<3){toast(\"Укажи причину минимум из 3 символов\");return;}if(!await askConfirm(\"Сохранить изменения\",\"Изменить \"+Object.keys(values).length+\" полей записи?\"))return;try{await rpc(\"admin_update_catalog\",{p_catalog:key,p_id:id,p_values:values,p_reason:reason.trim(),p_request_id:uid()});toast(\"Каталог сохранён\");await showCatalog(key);}catch(e){toast(\"Ошибка сохранения: \"+e.message);}}\nasync function showConfig(){shell(\"Настройки экономики\",'<div class=\"status\">Загружаем глобальные параметры...</div><div id=\"configItems\"></div>');try{const d=await rpc(\"admin_get_config\",{}),labels={start_balance:\"Стартовый баланс новых игроков\",market_commission:\"Комиссия авторынка\",rent_cap_hours:\"Лимит часов аренды\",rent_cap_payments:\"Лимит платежей аренды\"};const out=document.getElementById(\"configItems\");out.innerHTML=(d.items||[]).map((x,i)=>'<button class=\"player\" style=\"width:100%;text-align:left;color:inherit\" data-config=\"'+i+'\"><b>'+esc(labels[x.key]||x.key)+'</b><div class=\"itemSub\">'+esc(x.key===\"market_commission\"?Number(x.value)*100+\"%\":num(x.value))+'</div></button>').join(\"\");out.querySelectorAll(\"[data-config]\").forEach(b=>b.onclick=()=>editConfig(d.items[Number(b.dataset.config)],labels));}catch(e){document.getElementById(\"configItems\").textContent=\"Ошибка: \"+e.message;}}\nasync function editConfig(item,labels){const commission=item.key===\"market_commission\",raw=await askDialog(labels[item.key]||item.key,commission?\"Введи процент комиссии от 0 до 50.\":\"Введи новое целое значение.\",commission?String(Number(item.value)*100):String(item.value));if(raw===null)return;let value=Number(raw.replace(\",\",\".\").replace(/\\s/g,\"\"));if(!Number.isFinite(value)){toast(\"Некорректное число\");return;}if(commission){if(value<0||value>50){toast(\"Комиссия должна быть от 0 до 50%\");return;}value=value/100;}else if(!Number.isSafeInteger(value)||value<0){toast(\"Нужно целое неотрицательное число\");return;}const reason=await askDialog(\"Причина изменения\",\"Причина попадёт в журнал администратора.\",\"Настройка баланса экономики\");if(reason===null||reason.trim().length<3){toast(\"Укажи причину минимум из 3 символов\");return;}if(!await askConfirm(\"Сохранить настройку\",\"Подтвердить изменение параметра «\"+(labels[item.key]||item.key)+\"»?\"))return;try{await rpc(\"admin_update_config\",{p_key:item.key,p_value:value,p_reason:reason.trim(),p_request_id:uid()});toast(\"Настройка сохранена\");await showConfig();}catch(e){toast(\"Ошибка: \"+e.message);}}\nasync function showMarket(){shell(\"Авторынок\",'<div class=\"status\">Загружаем объявления и сделки...</div><div id=\"marketItems\"></div>');try{const d=await rpc(\"admin_market_overview\",{p_limit:100}),list=d.active_listings||[],trades=d.recent_trades||[],out=document.getElementById(\"marketItems\");out.innerHTML='<div class=\"section\">Активные объявления · '+list.length+'</div>'+list.map((x,i)=>'<div class=\"listing\"><b>'+esc(x.car_name||\"Автомобиль\")+'</b><div class=\"itemSub\">Продавец: '+esc(x.seller_name)+' · '+rub(x.price)+'</div><button class=\"btn danger full\" data-listing=\"'+i+'\">Снять объявление</button></div>').join(\"\")+'<div class=\"section\">Последние сделки</div><div class=\"panel\">'+(trades.map(t=>'<div class=\"item\"><b>'+esc(t.car_name||\"Авто\")+' · '+rub(t.price)+'</b><div class=\"itemSub\">'+esc(t.seller_name)+' → '+esc(t.buyer_name)+' · '+new Date(t.created_at).toLocaleString(\"ru-RU\")+'</div></div>').join(\"\")||'<div class=\"empty\">Сделок пока нет.</div>')+'</div>';out.querySelectorAll(\"[data-listing]\").forEach(b=>b.onclick=()=>closeListing(list[Number(b.dataset.listing)]));}catch(e){document.getElementById(\"marketItems\").textContent=\"Ошибка: \"+e.message;}}\nasync function closeListing(x){if(!await askConfirm(\"Снять объявление?\",\"Снять объявление \"+(x.car_name||\"авто\")+\" за \"+rub(x.price)+\"?\"))return;const reason=await askDialog(\"Причина снятия объявления\",\"Причина попадёт в журнал модерации.\",\"Модерация авторынка\");if(reason===null||reason.trim().length<3){toast(\"Укажи причину минимум из 3 символов\");return;}try{await rpc(\"admin_close_listing\",{p_listing_id:x.id,p_reason:reason.trim()});toast(\"Объявление снято\");await showMarket();}catch(e){toast(e.message);}}\nfunction showNotifications(){shell(\"Рассылка уведомлений\",'<div class=\"panel\"><b>Новое уведомление</b><div class=\"fieldLabel\">Заголовок</div><input id=\"noticeTitle\" placeholder=\"Например: Новость района\"><div class=\"fieldLabel\">Текст сообщения</div><textarea id=\"noticeBody\" placeholder=\"Текст, который появится в телефоне игрока\"></textarea><div class=\"fieldLabel\">Тип</div><select id=\"noticeKind\"><option value=\"info\">Информация</option><option value=\"reward\">Награда</option><option value=\"warning\">Предупреждение</option><option value=\"event\">Событие</option></select><div class=\"fieldLabel\">UUID игрока (необязательно, пусто = всем)</div><input id=\"noticeTarget\" placeholder=\"UUID конкретного игрока\"><button class=\"btn full\" id=\"sendNotice\">Отправить уведомление</button><div class=\"status\">Рассылка всем игрокам требует дополнительного подтверждения.</div></div>');document.getElementById(\"sendNotice\").onclick=async()=>{const title=document.getElementById(\"noticeTitle\").value.trim(),body=document.getElementById(\"noticeBody\").value.trim(),kind=document.getElementById(\"noticeKind\").value,target=document.getElementById(\"noticeTarget\").value.trim()||null;if(title.length<2||body.length<2){toast(\"Заполни заголовок и текст\");return;}if(!await askConfirm(\"Подтвердить отправку\",target?\"Отправить уведомление выбранному игроку?\":\"Отправить уведомление ВСЕМ игрокам?\"))return;try{const d=await rpc(\"admin_send_notification\",{p_kind:kind,p_title:title,p_body:body,p_target_user:target});toast(\"Отправлено. Получателей: \"+num(d.sent));}catch(e){toast(e.message);}};}\nasync function sendNotification(target){const title=await askDialog(\"Заголовок уведомления\",\"Сообщение от администрации\",\"Сообщение от администрации\");if(title===null)return;const body=await askDialog(\"Текст уведомления\",\"Текст появится в телефоне игрока.\",\"\",{multiline:true});if(body===null)return;if(title.trim().length<2||body.trim().length<2){toast(\"Заполни заголовок и текст\");return;}if(!await askConfirm(\"Отправить уведомление\",\"Отправить сообщение выбранному игроку?\"))return;try{const d=await rpc(\"admin_send_notification\",{p_kind:\"info\",p_title:title.trim(),p_body:body.trim(),p_target_user:target});toast(\"Уведомление отправлено\");}catch(e){toast(e.message);}}\nasync function showObjectBuilder(){\n shell(\"Конструктор объектов района\",\n  '<div class=\"panel\"><div class=\"row\"><b>Новый объект</b><span class=\"tag\">DRAFT → LIVE</span></div><div class=\"status\">Создай дом, гараж, бизнес или автомобиль. Сначала сохраняется черновик — публикация отдельным подтверждением.</div><select id=\"obType\"><option value=\"house\">🏠 Новый дом</option><option value=\"garage\">🚗 Новый гараж</option><option value=\"business\">🏬 Новый бизнес</option><option value=\"car\">🚘 Новый автомобиль</option></select><button class=\"btn full\" id=\"obCreate\">＋ Создать объект</button></div><div class=\"section\">Каталог и черновики</div><div id=\"obStatus\" class=\"status\">Загружаем объекты…</div><div id=\"obItems\"></div>');\n document.getElementById(\"obCreate\").onclick=function(){createObject(document.getElementById(\"obType\").value,null)};\n await loadObjectBuilder();\n}\nfunction obTypeName(t){return ({house:\"Дом\",garage:\"Гараж\",business:\"Бизнес\",car:\"Автомобиль\"})[t]||t}\nasync function loadObjectBuilder(){\n const status=document.getElementById(\"obStatus\"),out=document.getElementById(\"obItems\");\n if(!out)return;\n status.textContent=\"Загружаем каталоги из Supabase…\";out.innerHTML=\"\";\n try{\n  const d=await rpc(\"admin_object_list\",{}),items=d.items||[];\n  status.textContent=\"Объектов и черновиков: \"+items.length+\". Опубликованные объекты уже доступны игре; отключённые остаются в базе для сохранения прогресса игроков.\";\n  out.innerHTML=items.map((x,i)=>{\n   const label=x.status===\"draft\"?\"ЧЕРНОВИК\":x.status===\"disabled\"?\"СНЯТ С ПРОДАЖИ\":\"ОПУБЛИКОВАН\";\n   const cls=x.status===\"disabled\"?\"ban\":\"\";\n   const action=x.status===\"draft\"?'<button class=\"btn\" data-ob-publish=\"'+i+'\">Опубликовать</button>':\n    '<button class=\"btn secondary\" data-ob-toggle=\"'+i+'\">'+(x.status===\"disabled\"?\"Вернуть в продажу\":\"Снять с продажи\")+'</button>';\n   return '<div class=\"listing\"><div class=\"row\"><b>'+esc(x.name||x.object_id)+'</b><span class=\"tag '+cls+'\">'+label+'</span></div><div class=\"itemSub\">'+esc(obTypeName(x.object_type))+' · ID: '+esc(x.object_id)+'</div><div class=\"actions\"><button class=\"btn secondary\" data-ob-edit=\"'+i+'\">Настроить</button>'+action+'</div></div>';\n  }).join(\"\")||'<div class=\"empty\">Каталог пока пуст.</div>';\n  out.querySelectorAll(\"[data-ob-edit]\").forEach(b=>b.onclick=()=>createObject(items[Number(b.dataset.obEdit)].object_type,items[Number(b.dataset.obEdit)].payload));\n  out.querySelectorAll(\"[data-ob-publish]\").forEach(b=>b.onclick=()=>publishObject(items[Number(b.dataset.obPublish)]));\n  out.querySelectorAll(\"[data-ob-toggle]\").forEach(b=>b.onclick=()=>toggleObject(items[Number(b.dataset.obToggle)]));\n }catch(e){status.textContent=\"Не удалось загрузить каталог: \"+(e.message||e);}\n}\nasync function obValue(title,message,initial,kind){\n const raw=await askDialog(title,message,initial===undefined||initial===null?\"\":String(initial),{multiline:kind===\"json\",inputType:kind===\"number\"?\"number\":\"text\"});\n return raw;\n}\nasync function obNumber(title,message,initial,min,max){\n const raw=await obValue(title,message,initial,\"number\");\n if(raw===null)return null;\n const n=Number(String(raw).replace(/\\s/g,\"\"));\n if(!Number.isSafeInteger(n)||n<min||n>max)throw new Error(title+\": введи целое число от \"+min+\" до \"+max+\".\");\n return n;\n}\nasync function createObject(type,current){\n try{\n  const p=Object.assign({},current||{}),isNew=!current;\n  if(isNew){\n   const id=await obValue(\"ID объекта\",\"Латиница, цифры и _. Например: garage_05. Для гаража ID до 30 символов\",\"\", \"text\");\n   if(id===null)return;\n   p.id=id.trim().toLowerCase();\n  }\n  if(!/^[a-z][a-z0-9_]{1,39}$/.test(String(p.id||\"\")))throw new Error(\"ID: только латинские буквы, цифры и _, от 2 до 40 символов.\");\n  const name=await obValue(\"Название объекта\",\"Как объект будет называться в игре.\",p.name||\"\");\n  if(name===null)return;p.name=name.trim();\n  if(p.name.length<2||p.name.length>80)throw new Error(\"Название должно содержать от 2 до 80 символов.\");\n  if(type===\"house\"){\n   p.tier=await obValue(\"Тип дома\",\"Введи код: old — старый, std — стандартный, adv — продвинутый. Картинка дома автоматически подставится по выбранному типу.\",p.tier||\"old\");\n   if(p.tier===null)return;p.tier=p.tier.trim().toLowerCase();\n   p.price=await obNumber(\"Цена дома\",\"Стоимость покупки в рублях.\",p.price===undefined?100000:p.price,0,1000000000000);if(p.price===null)return;\n   p.flats=await obNumber(\"Количество квартир\",\"Число квартир в доме.\",p.flats===undefined?10:p.flats,1,1000);if(p.flats===null)return;\n   p.rent_per_hour=await obNumber(\"Аренда за час\",\"Доход от дома в час, руб.\",p.rent_per_hour===undefined?500:p.rent_per_hour,0,1000000000);if(p.rent_per_hour===null)return;\n   const sample=[{id:String(p.id).slice(0,30)+\"_w1\",name:\"Убрать подъезд\",description:\"Убрать мусор и подготовить дом к ремонту.\",cost:5000,minutes:5,tool:\"clean\",xp:15,requires:null,sort:1}];\n   const works=await obValue(\"Требования и ремонты\",\"JSON-массив работ. У каждой работы: id, name, description, cost, minutes, tool, xp, requires, sort. Инструменты: hammer, screw, clean, roller, elec, wrench, plumb, build, perf.\",JSON.stringify(Array.isArray(p.works)?p.works:sample,null,2),\"json\");\n   if(works===null)return;try{p.works=JSON.parse(works)}catch(e){throw new Error(\"В требованиях некорректный JSON.\");}\n   if(!Array.isArray(p.works)||!p.works.length||p.works.length>50)throw new Error(\"Для дома добавь от 1 до 50 работ.\");\n  }else if(type===\"garage\"){\n   p.tier=await obValue(\"Тип гаража\",\"n — обычный (1 место), u — улучшенный (2), a — продвинутый (3).\",p.tier||\"n\");\n   if(p.tier===null)return;p.tier=p.tier.trim().toLowerCase();\n   p.slots=({n:1,u:2,a:3})[p.tier]||0;\n   p.price=await obNumber(\"Цена гаража\",\"Стоимость покупки в рублях.\",p.price===undefined?40000:p.price,1,1000000000000);if(p.price===null)return;\n  }else if(type===\"business\"){\n   p.cost=await obNumber(\"Цена открытия бизнеса\",\"Стоимость покупки в рублях.\",p.cost===undefined?60000:p.cost,1,1000000000000);if(p.cost===null)return;\n   p.income_per_hour=await obNumber(\"Доход в час\",\"Пассивный доход в рублях за час.\",p.income_per_hour===undefined?1500:p.income_per_hour,1,1000000000);if(p.income_per_hour===null)return;\n   p.min_level=await obNumber(\"Минимальная репутация\",\"Уровень репутации для открытия.\",p.min_level===undefined?1:p.min_level,1,1000);if(p.min_level===null)return;\n   p.icon=await obValue(\"Иконка бизнеса\",\"Эмодзи для карточки бизнеса.\",p.icon||\"🏬\");if(p.icon===null)return;\n   p.description=await obValue(\"Описание бизнеса\",\"Короткое описание (до 300 символов).\",p.description||\"\");if(p.description===null)return;\n  }else if(type===\"car\"){\n   p.class=await obValue(\"Класс автомобиля\",\"economy, comfort, business, suv, sport или premium.\",p.class||\"economy\");if(p.class===null)return;p.class=p.class.trim().toLowerCase();\n   p.price=await obNumber(\"Цена автомобиля\",\"Стоимость в рублях.\",p.price===undefined?100000:p.price,1,1000000000000);if(p.price===null)return;\n   p.hp=await obNumber(\"Мощность\",\"Лошадиные силы.\",p.hp===undefined?100:p.hp,1,5000);if(p.hp===null)return;\n   p.color=await obValue(\"Цвет автомобиля\",\"HEX-цвет, например #e74c3c.\",p.color||\"#4b83ff\");if(p.color===null)return;\n   p.body_style=await obValue(\"Тип кузова\",\"h — компактный, s — седан, v — внедорожник, c — купе.\",p.body_style||\"s\");if(p.body_style===null)return;p.body_style=p.body_style.trim().toLowerCase();\n  }else throw new Error(\"Неизвестный тип объекта.\");\n  const reason=await obValue(\"Причина сохранения\",\"Причина попадёт в журнал администратора.\",\"Добавление или настройка объекта\");\n  if(reason===null||reason.trim().length<3)return;\n  await rpc(\"admin_object_save_draft\",{p_object_type:type,p_payload:p,p_reason:reason.trim(),p_request_id:uid()});\n  toast(\"Черновик сохранён: \"+p.name);\n  if(await askConfirm(\"Опубликовать объект?\",\"Черновик сохранён. Опубликовать объект и добавить его в игру?\")){\n   await rpc(\"admin_object_publish\",{p_object_type:type,p_object_id:p.id,p_reason:reason.trim(),p_request_id:uid()});\n   toast(\"Объект опубликован и отправлен в игровой каталог.\");\n  }\n  await loadObjectBuilder();\n }catch(e){toast(\"Не удалось сохранить объект: \"+(e.message||e));}\n}\nasync function publishObject(item){\n if(!await askConfirm(\"Опубликовать объект?\",\"Объект «\"+(item.name||item.object_id)+\"» станет доступен в игре.\"))return;\n const reason=await obValue(\"Причина публикации\",\"Причина попадёт в журнал администратора.\",\"Публикация нового объекта\");\n if(reason===null||reason.trim().length<3)return;\n try{await rpc(\"admin_object_publish\",{p_object_type:item.object_type,p_object_id:item.object_id,p_reason:reason.trim(),p_request_id:uid()});toast(\"Объект опубликован.\");await loadObjectBuilder();}catch(e){toast(\"Ошибка публикации: \"+e.message);}\n}\nasync function toggleObject(item){\n const active=item.status===\"disabled\";\n const verb=active?\"вернуть в продажу\":\"снять с продажи\";\n if(!await askConfirm(\"Изменить статус?\",\"Объект будет \"+verb+\". Уже купленные игроками объекты и их прогресс сохранятся.\"))return;\n const reason=await obValue(\"Причина изменения статуса\",\"Причина попадёт в журнал администратора.\",active?\"Возврат объекта в продажу\":\"Временное снятие с продажи\");\n if(reason===null||reason.trim().length<3)return;\n try{await rpc(\"admin_object_set_active\",{p_object_type:item.object_type,p_object_id:item.object_id,p_active:active,p_reason:reason.trim(),p_request_id:uid()});toast(active?\"Объект снова доступен для покупки.\":\"Объект снят с продажи.\");await loadObjectBuilder();}catch(e){toast(\"Ошибка изменения статуса: \"+e.message);}\n}\n\nasync function showAntiCheat(){\n shell(\"Античит и мониторинг\",\n  '<div class=\"panel\"><div class=\"row\"><b>Период анализа</b><span class=\"tag\">SERVER DATA</span></div><select id=\"acHours\"><option value=\"24\">Последние 24 часа</option><option value=\"168\">Последние 7 дней</option><option value=\"720\">Последние 30 дней</option></select><button class=\"btn full\" id=\"acRefresh\">Обновить мониторинг</button><div class=\"status\">Мониторинг только отмечает необычные действия. Автоматической блокировки игроков нет.</div></div><div id=\"acContent\"><div class=\"empty\">Загрузка...</div></div>');\n document.getElementById(\"acHours\").onchange=loadAntiCheat;\n document.getElementById(\"acRefresh\").onclick=loadAntiCheat;\n await loadAntiCheat();\n}\nasync function loadAntiCheat(){\n const out=document.getElementById(\"acContent\");\n if(!out)return;\n out.innerHTML='<div class=\"empty\">Загружаем данные из Supabase...</div>';\n try{\n  const hours=Number(document.getElementById(\"acHours\").value);\n  const [d,race]=await Promise.all([rpc(\"admin_anticheat_snapshot\",{p_hours:hours,p_limit:100}),rpc(\"admin_racing_monitoring_snapshot\",{p_hours:hours,p_limit:100})]);\n  const s=d.summary||{},alerts=d.alerts||[],runs=d.minigame_runs||[],earnings=d.earnings||[];\n  const rs=race.summary||{},rm=race.modes||{},raceAlerts=race.alerts||[],raceResults=race.results||[];\n  const alertHTML=alerts.map(x=>\n   '<div class=\"audit\"><div class=\"row\"><b>'+esc(x.title||\"Сигнал\")+'</b><span class=\"tag '+(x.severity===\"high\"?\"ban\":\"\")+'\">'+(x.severity===\"high\"?\"ВЫСОКИЙ РИСК\":\"ПРОВЕРИТЬ\")+'</span></div><div class=\"itemSub\">'+esc(x.player_name||\"Игрок\")+'</div><div class=\"itemSub\">'+esc(x.details||\"\")+'</div><div class=\"itemSub\">Событий: '+num(x.event_count)+' · Сумма: '+rub(x.amount)+'</div><div class=\"itemSub\">'+(x.last_at?new Date(x.last_at).toLocaleString(\"ru-RU\"):\"\")+'</div><button class=\"btn secondary full\" data-ac-player=\"'+esc(x.user_id)+'\">Открыть профиль игрока</button></div>'\n  ).join(\"\")||'<div class=\"empty\">Подозрительных сигналов не найдено.<br>Это не доказывает отсутствие накрутки.</div>';\n  const gameNames={wire:\"Проводка\",leak:\"Утечка\",trash:\"Мусор\",del:\"Мини-игра\"};\n  const runsHTML=runs.map(x=>\n   '<div class=\"audit\"><div class=\"row\"><b>'+esc(gameNames[x.game_id]||x.game_id||\"Мини-игра\")+'</b><b>'+rub(x.reward)+'</b></div><div class=\"itemSub\">Игрок: '+esc(x.player_name||\"Игрок\")+'</div><div class=\"itemSub\">Результат: '+num(x.score)+'/100 · Длительность: '+num(x.duration_seconds)+' сек.</div><div class=\"itemSub\">'+(x.completed_at?new Date(x.completed_at).toLocaleString(\"ru-RU\"):\"\")+'</div><button class=\"btn secondary full\" data-ac-player=\"'+esc(x.user_id)+'\">Открыть профиль</button></div>'\n  ).join(\"\")||'<div class=\"empty\">За этот период мини-игр нет.</div>';\n  const earnHTML=earnings.map(x=>\n   '<div class=\"audit\"><div class=\"row\"><b>'+esc(x.player_name||\"Игрок\")+'</b><b>+'+rub(x.amount)+'</b></div><div class=\"itemSub\">Операция: '+esc(x.kind||\"начисление\")+(x.ref?\" · \"+esc(x.ref):\"\")+'</div><div class=\"itemSub\">'+(x.created_at?new Date(x.created_at).toLocaleString(\"ru-RU\"):\"\")+'</div><button class=\"btn secondary full\" data-ac-player=\"'+esc(x.user_id)+'\">Открыть профиль</button></div>'\n  ).join(\"\")||'<div class=\"empty\">Начислений за период нет.</div>';\n  const raceModeNames={endless:\"Бесконечная дорога\",time:\"Гонка на время\",coins:\"Сбор денег\"};\n  const medalNames={gold:\"Золото\",silver:\"Серебро\",bronze:\"Бронза\"};\n  const bestRaceTime=rm.time&&rm.time.best_elapsed_ms!==null&&rm.time.best_elapsed_ms!==undefined?(Number(rm.time.best_elapsed_ms)/1000).toFixed(1)+\" сек.\":\"—\";\n  const raceAlertHTML=raceAlerts.map(x=>\n   '<div class=\"audit\"><div class=\"row\"><b>'+esc(x.title||\"Сигнал гонок\")+'</b><span class=\"tag ban\">ПРОВЕРИТЬ</span></div><div class=\"itemSub\">'+esc(x.player_name||\"Игрок\")+'</div><div class=\"itemSub\">'+esc(x.details||\"\")+'</div><div class=\"itemSub\">Событий: '+num(x.event_count)+' · Награда: '+rub(x.amount)+'</div><div class=\"itemSub\">'+(x.last_at?new Date(x.last_at).toLocaleString(\"ru-RU\"):\"\")+'</div><button class=\"btn secondary full\" data-ac-player=\"'+esc(x.user_id)+'\">Открыть профиль игрока</button></div>'\n  ).join(\"\")||'<div class=\"empty\">Подозрительных результатов гонок не найдено.</div>';\n  const raceResultsHTML=raceResults.map(x=>\n   '<div class=\"audit\"><div class=\"row\"><b>'+esc(raceModeNames[x.mode]||x.mode||\"Гонка\")+'</b><b>'+rub(x.reward)+'</b></div><div class=\"itemSub\">Игрок: '+esc(x.player_name||\"Игрок\")+' · Авто: '+esc(x.car_model_id||\"—\")+'</div><div class=\"itemSub\">Дистанция: '+num(x.distance_m)+' м · Время: '+(Number(x.elapsed_ms||0)/1000).toFixed(1)+' сек.</div><div class=\"itemSub\">Монеты: '+num(x.coins_count)+' ('+rub(x.coins_value)+') · Столкновения: '+num(x.collisions)+'</div><div class=\"itemSub\">Результат: '+(x.successful?\"Успешно\":\"Не пройдено\")+' · Медаль: '+esc(medalNames[x.medal]||\"—\")+' · Сложность: '+esc(x.difficulty||\"—\")+'</div><div class=\"itemSub\">'+(x.created_at?new Date(x.created_at).toLocaleString(\"ru-RU\"):\"\")+'</div><button class=\"btn secondary full\" data-ac-player=\"'+esc(x.user_id)+'\">Открыть профиль</button></div>'\n  ).join(\"\")||'<div class=\"empty\">За выбранный период гонок нет.</div>';\n  const raceModeHTML='<div class=\"section\">Статистика по режимам</div><div class=\"grid\">'+\n   card(\"🛣️\",num(rm.endless&&rm.endless.runs),\"Бесконечная дорога · заездов\")+\n   card(\"📏\",num(rm.endless&&rm.endless.distance_m)+\" м\",\"Дистанция в бесконечном режиме\")+\n   card(\"⏱️\",num(rm.time&&rm.time.runs),\"Гонка на время · заездов\")+\n   card(\"🏁\",num(rm.time&&rm.time.successful),\"Успешно пройдено на время\")+\n   card(\"🪙\",num(rm.coins&&rm.coins.coins),\"Монет собрано в режиме «Сбор денег»\")+\n   card(\"💰\",rub(rm.coins&&rm.coins.rewards),\"Награды режима «Сбор денег»\")+'</div>';\n  out.innerHTML='<div class=\"section\">Статистика за период</div><div class=\"grid\">'+card(\"🎮\",num(s.minigame_runs),\"Мини-игр завершено\")+card(\"💯\",num(s.perfect_runs),\"Идеальных результатов\")+card(\"💰\",rub(s.earned_total),\"Начислено игрокам\")+card(\"📋\",num(s.earning_transactions),\"Операций начисления\")+'</div><div class=\"section\">Гонки · общая статистика</div><div class=\"grid\">'+card(\"🏁\",num(rs.races_total),\"Гонок завершено\")+card(\"👥\",num(rs.players_total),\"Уникальных игроков\")+card(\"💸\",rub(rs.rewards_total),\"Выплачено за гонки\")+card(\"🛣️\",num(rs.distance_total_m)+\" м\",\"Общая дистанция\")+card(\"💥\",num(rs.collisions_total),\"Столкновений\")+card(\"🪙\",num(rs.coins_total),\"Собрано монет\")+card(\"💵\",rub(rs.coin_value_total),\"Стоимость собранных монет\")+card(\"🥇\",num(rs.gold_medals),\"Золотых медалей\")+card(\"🥈\",num(rs.silver_medals),\"Серебряных медалей\")+card(\"🥉\",num(rs.bronze_medals),\"Бронзовых медалей\")+card(\"🚦\",num(rs.active_sessions),\"Активных заездов\")+card(\"⌛\",num(rs.expired_sessions),\"Истёкших заездов\")+card(\"⏱️\",bestRaceTime,\"Лучшее время в режиме на время\")+'</div>'+raceModeHTML+'<div class=\"section\">Гонки · подозрительные сигналы · '+raceAlerts.length+'</div>'+raceAlertHTML+'<div class=\"section\">Гонки · последние заезды · '+raceResults.length+'</div>'+raceResultsHTML+'<div class=\"section\">Подозрительные сигналы мини-игр · '+alerts.length+'</div>'+alertHTML+'<div class=\"section\">История мини-игр · '+runs.length+'</div>'+runsHTML+'<div class=\"section\">История начислений · '+earnings.length+'</div>'+earnHTML+'<div class=\"panel\"><div class=\"small\">Обновлено: '+(race.generated_at?new Date(race.generated_at).toLocaleString(\"ru-RU\"):d.generated_at?new Date(d.generated_at).toLocaleString(\"ru-RU\"):\"—\")+'</div><div class=\"status\">Сигналы основаны на сохранённых серверных данных и могут требовать ручной проверки. Результат не является доказательством нарушения.</div></div>';\n  out.querySelectorAll(\"[data-ac-player]\").forEach(b=>b.onclick=()=>openPlayer(b.dataset.acPlayer));\n }catch(e){\n  out.innerHTML='<div class=\"panel\"><b>Не удалось загрузить мониторинг</b><div class=\"itemSub\">'+esc(e.message||e)+'</div><div class=\"status\">Проверь, что функция admin_anticheat_snapshot установлена в Supabase и у аккаунта есть права администратора.</div></div>';\n }\n}\nasync function showAudit(){shell(\"Журнал действий\",'<div class=\"status\">Загружаем последние действия...</div><div id=\"auditItems\"></div>');try{const d=await rpc(\"admin_list_audit\",{p_limit:100,p_offset:0}),items=d.items||[],out=document.getElementById(\"auditItems\");out.innerHTML=items.map(x=>'<div class=\"audit\"><b>'+esc(x.action)+'</b><div class=\"itemSub\">'+new Date(x.created_at).toLocaleString(\"ru-RU\")+' · '+esc(x.admin_name||\"Администратор\")+(x.target_name?\" → \"+esc(x.target_name):\"\")+'</div>'+(x.reason?'<div class=\"itemSub\">Причина: '+esc(x.reason)+'</div>':\"\")+'</div>').join(\"\")||'<div class=\"empty\">Записей пока нет.</div>';}catch(e){document.getElementById(\"auditItems\").textContent=\"Ошибка: \"+e.message;}}\nasync function logout(){if(!await askConfirm(\"Выйти из аккаунта\",\"Завершить сессию администратора на этом устройстве?\"))return;try{const r=await fetch(BASE+\"/auth/v1/logout\",{method:\"POST\",headers:{apikey:KEY,Authorization:\"Bearer \"+TOKEN}});if(!r.ok)throw new Error(\"HTTP \"+r.status);app.innerHTML='<h1>Вы вышли</h1><p>Сессия Supabase завершена. Закрой панель. При следующем запуске потребуется войти заново.</p>';}catch(e){toast(\"Не удалось завершить сессию: \"+e.message);}}\nrenderHome(INITIAL);\n</script></body></html>"
    .replace("__TOKEN__", JSON.stringify(session.access_token))
    .replace("__ADMIN_ID__", JSON.stringify(session.user.id))
    .replace("__INITIAL__", JSON.stringify(d));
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
    const stats = await dashboard();
    await showDashboard(stats, s);
  } catch (e) {
    await showMessage("RAYON ADMIN · Ошибка",e.message || String(e));
  }
}
await main();
Script.complete();
