// Проверка синтаксиса встроенного скрипта игры (запускается в CI).
import { readFileSync } from "node:fs";
const html = readFileSync(new URL("../web/index.html", import.meta.url), "utf8");
const m = html.match(/<script>([\s\S]*)<\/script>/);
if (!m) { console.error("script not found"); process.exit(1); }
try { new Function(m[1]); console.log("web/index.html: синтаксис OK"); }
catch (e) { console.error("Синтаксическая ошибка:", e.message); process.exit(1); }
