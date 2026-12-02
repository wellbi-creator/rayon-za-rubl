// RAYON ADMIN — Medium iPhone Home Screen Widget
// Uses the same secure Scriptable Keychain session as RayonAdmin.js.
// Widget uses the active legacy anon key for Scriptable's native Request compatibility.
// Authenticated user access is still enforced by the saved admin access token and database RPC.
// Run RayonAdmin.js once and sign in before adding this widget.

const SUPABASE_URL = "https://orkyrzwtywwxctqdzhjn.supabase.co";
const SUPABASE_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im9ya3lyend0eXd3eGN0cWR6aGpuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTU5NjM1NjAsImV4cCI6MjExMTUzOTU2MH0.qDJzQazSa0UfEUpLkaRgEKxP5cufiXDw--VMVtjhcmk";
const SESSION_KEY = "rayon_admin_session_v2";
const REFRESH_MINUTES = 30;

function parseJSON(raw) {
  try { return JSON.parse(raw); } catch (e) { return null; }
}

function saveSession(data) {
  const session = {
    access_token: data.access_token,
    refresh_token: data.refresh_token,
    expires_at: data.expires_at || (Math.floor(Date.now() / 1000) + Number(data.expires_in || 3600)),
    user: data.user
  };
  Keychain.set(SESSION_KEY, JSON.stringify(session));
  return session;
}

function readSession() {
  try {
    if (!Keychain.contains(SESSION_KEY)) return null;
    const value = parseJSON(Keychain.get(SESSION_KEY));
    if (!value || !value.access_token || !value.refresh_token || !value.user || !value.user.id) return null;
    return value;
  } catch (e) {
    return null;
  }
}

async function requestJSON(url, method, body, token) {
  const req = new Request(url);
  req.method = method || "GET";
  const headers = {
    "apikey": SUPABASE_KEY,
    "Content-Type": "application/json"
  };
  if (token) headers.Authorization = "Bearer " + token;
  req.headers = headers;
  if (body !== undefined) req.body = JSON.stringify(body);

  const raw = await req.loadString();
  const status = req.response ? req.response.statusCode : 0;
  const data = parseJSON(raw);

  if (status < 200 || status >= 300) {
    const message = data && (data.message || data.msg || data.error_description || data.error) || raw || ("HTTP " + status);
    const error = new Error(String(message));
    error.statusCode = status;
    throw error;
  }
  return data === null ? raw : data;
}

async function getDashboard() {
  let session = readSession();
  if (!session) throw new Error("Сначала открой RAYON ADMIN и войди в аккаунт.");

  const needsRefresh = Number(session.expires_at || 0) <= Math.floor(Date.now() / 1000) + 180;
  if (needsRefresh) {
    const refreshed = await requestJSON(
      SUPABASE_URL + "/auth/v1/token?grant_type=refresh_token",
      "POST",
      { refresh_token: session.refresh_token },
      null
    );
    session = saveSession(refreshed);
  }

  try {
    return await requestJSON(
      SUPABASE_URL + "/rest/v1/rpc/admin_dashboard_snapshot_v2",
      "POST",
      {},
      session.access_token
    );
  } catch (e) {
    if (e.statusCode !== 401) throw e;
    const refreshed = await requestJSON(
      SUPABASE_URL + "/auth/v1/token?grant_type=refresh_token",
      "POST",
      { refresh_token: session.refresh_token },
      null
    );
    session = saveSession(refreshed);
    return await requestJSON(
      SUPABASE_URL + "/rest/v1/rpc/admin_dashboard_snapshot_v2",
      "POST",
      {},
      session.access_token
    );
  }
}

function money(value) {
  return Math.round(Number(value || 0)).toLocaleString("ru-RU") + " ₽";
}

function count(value) {
  return Math.round(Number(value || 0)).toLocaleString("ru-RU");
}

function addMetric(parent, icon, value, label, valueSize) {
  const card = parent.addStack();
  card.layoutVertically();
  card.backgroundColor = new Color("#14243B");
  card.cornerRadius = 11;
  card.setPadding(6, 9, 5, 8);
  card.size = new Size(151, 47);

  const top = card.addStack();
  top.centerAlignContent();
  const numberText = top.addText(String(value));
  numberText.font = Font.boldSystemFont(valueSize || 16);
  numberText.textColor = new Color("#E8F0FF");
  numberText.lineLimit = 1;
  numberText.minimumScaleFactor = 0.72;

  card.addSpacer(2);
  const caption = card.addText(icon + "  " + label);
  caption.font = Font.mediumSystemFont(9);
  caption.textColor = new Color("#91A4C2");
  caption.lineLimit = 1;
  caption.minimumScaleFactor = 0.75;
  return card;
}

function makeWidget(stats, updatedAt) {
  const widget = new ListWidget();
  const gradient = new LinearGradient();
  gradient.colors = [new Color("#0C1830"), new Color("#091326")];
  gradient.locations = [0, 1];
  widget.backgroundGradient = gradient;
  widget.setPadding(11, 12, 9, 12);
  widget.url = "scriptable:///run?scriptName=Rayon%20Admin";

  const header = widget.addStack();
  header.centerAlignContent();

  const logo = header.addStack();
  logo.size = new Size(25, 25);
  logo.backgroundColor = new Color("#2468D8");
  logo.cornerRadius = 8;
  logo.centerAlignContent();
  logo.addSpacer();
  const r = logo.addText("R");
  r.font = Font.boldSystemFont(15);
  r.textColor = Color.white();
  logo.addSpacer();

  header.addSpacer(7);
  const brand = header.addStack();
  brand.layoutVertically();
  const title = brand.addText("RAYON ADMIN");
  title.font = Font.boldSystemFont(11);
  title.textColor = new Color("#E8F0FF");
  const subtitle = brand.addText("Район за рубль");
  subtitle.font = Font.mediumSystemFont(8);
  subtitle.textColor = new Color("#8193B2");
  header.addSpacer();

  const live = header.addText("● LIVE");
  live.font = Font.boldSystemFont(8);
  live.textColor = new Color("#6BE0AE");

  widget.addSpacer(7);

  const row1 = widget.addStack();
  row1.spacing = 7;
  addMetric(row1, "👥", count(stats.total_players), "Всего игроков", 17);
  addMetric(row1, "📈", money(stats.lifetime_earned), "Заработано за всё время", 14);

  widget.addSpacer(6);

  const row2 = widget.addStack();
  row2.spacing = 7;
  addMetric(row2, "🆕", count(stats.new_24h), "Новые за 24 часа", 17);
  addMetric(row2, "💰", money(stats.total_balance), "Общий баланс", 14);

  widget.addSpacer(5);

  const footer = widget.addStack();
  footer.centerAlignContent();
  const updated = footer.addText("Обновлено " + updatedAt);
  updated.font = Font.mediumSystemFont(8);
  updated.textColor = new Color("#7185A6");
  footer.addSpacer();
  const refresh = footer.addText("АВТООБНОВЛЕНИЕ");
  refresh.font = Font.boldSystemFont(7);
  refresh.textColor = new Color("#587EB8");

  widget.refreshAfterDate = new Date(Date.now() + REFRESH_MINUTES * 60 * 1000);
  return widget;
}

function makeMessageWidget(message) {
  const widget = new ListWidget();
  widget.backgroundColor = new Color("#091326");
  widget.setPadding(15, 15, 15, 15);
  const title = widget.addText("RAYON ADMIN");
  title.font = Font.boldSystemFont(13);
  title.textColor = new Color("#E8F0FF");
  widget.addSpacer(8);
  const body = widget.addText(message);
  body.font = Font.mediumSystemFont(11);
  body.textColor = new Color("#91A4C2");
  body.lineLimit = 4;
  widget.refreshAfterDate = new Date(Date.now() + 10 * 60 * 1000);
  return widget;
}

async function main() {
  let widget;
  try {
    const stats = await getDashboard();
    const stamp = new Date().toLocaleTimeString("ru-RU", {hour:"2-digit",minute:"2-digit"});
    widget = makeWidget(stats, stamp);
  } catch (e) {
    widget = makeMessageWidget("Не удалось загрузить статистику. " + (e.message || String(e)));
  }

  if (config.runsInWidget) {
    Script.setWidget(widget);
  } else {
    await widget.presentMedium();
  }
  Script.complete();
}

await main();
