// Проверка синтаксиса встроенных скриптов главной страницы игры.
// Запускается в CI и не меняет файлы проекта.
import { readFileSync } from "node:fs";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const scripts = [...html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi)]
  .filter((match) => !/\bsrc\s*=/i.test(match[1]))
  .map((match) => match[2])
  .filter((source) => source.trim().length > 0);

if (scripts.length === 0) {
  console.error("В index.html не найдены встроенные скрипты");
  process.exit(1);
}

for (let i = 0; i < scripts.length; i++) {
  try {
    // Compile only; do not execute game code in CI.
    new Function(scripts[i]);
  } catch (error) {
    console.error(`Синтаксическая ошибка во встроенном скрипте #${i + 1}:`, error.message);
    process.exit(1);
  }
}

console.log(`index.html: синтаксис ${scripts.length} встроенных скриптов OK`);
