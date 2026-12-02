// Prepare the existing Telegram Mini App for a local Capacitor WebView.
 // Keep the original root index.html and web module paths unchanged.
import { cpSync, existsSync, mkdirSync, rmSync, copyFileSync } from "node:fs";
import { resolve } from "node:path";

const root = process.cwd();
const dist = resolve(root, "dist");
const sourceHtml = resolve(root, "index.html");
const sourceWeb = resolve(root, "web");
const sourceConfig = resolve(sourceWeb, "config.js");

if (!existsSync(sourceHtml)) throw new Error("Root index.html was not found");
if (!existsSync(sourceWeb)) throw new Error("web/ directory was not found");
if (!existsSync(sourceConfig)) {
  throw new Error("web/config.js is required to connect the game to Supabase");
}

rmSync(dist, { recursive: true, force: true });
mkdirSync(dist, { recursive: true });
copyFileSync(sourceHtml, resolve(dist, "index.html"));
cpSync(sourceWeb, resolve(dist, "web"), { recursive: true });

const builtApi = resolve(dist, "web/src/api.js");
if (!existsSync(builtApi)) throw new Error("web/src/api.js was not copied into the mobile bundle");

console.log("Mobile web bundle prepared: dist/index.html + dist/web/");
