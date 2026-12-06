// Prepare the existing Telegram Mini App for a local Capacitor WebView.
// Bundle only the shared API entry so native Capacitor plugins resolve in iOS.
import { cpSync, existsSync, mkdirSync, rmSync, copyFileSync } from "node:fs";
import { resolve } from "node:path";
import { build } from "esbuild";

const root = process.cwd();
const dist = resolve(root, "dist");
const sourceHtml = resolve(root, "index.html");
const sourceWeb = resolve(root, "web");
const sourceConfig = resolve(sourceWeb, "config.js");

if (!existsSync(sourceHtml)) throw new Error("Root index.html was not found");
if (!existsSync(sourceWeb)) throw new Error("web/ directory was not found");
if (!existsSync(sourceConfig)) throw new Error("web/config.js is required to connect the game to Supabase");

rmSync(dist, { recursive: true, force: true });
mkdirSync(dist, { recursive: true });
copyFileSync(sourceHtml, resolve(dist, "index.html"));
cpSync(sourceWeb, resolve(dist, "web"), { recursive: true });

// Keep image and other static assets available inside the Capacitor WebView.
const sourceAssets = resolve(root, "assets");
if (existsSync(sourceAssets)) cpSync(sourceAssets, resolve(dist, "assets"), { recursive: true });

await build({
  entryPoints: [resolve(sourceWeb, "src/api.js")],
  outfile: resolve(dist, "web/src/api.bundle.js"),
  bundle: true,
  format: "esm",
  platform: "browser",
  target: ["safari15"],
  external: ["https://esm.sh/@supabase/supabase-js@2"],
  sourcemap: false,
  logLevel: "info",
});

if (!existsSync(resolve(dist, "web/src/api.bundle.js"))) throw new Error("API bundle was not generated");
console.log("Mobile web bundle prepared: dist/index.html + dist/web/ + bundled API.");
