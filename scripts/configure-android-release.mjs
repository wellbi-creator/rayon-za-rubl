import { readFileSync, writeFileSync } from "node:fs";

const gradlePath = "android/app/build.gradle";
let source = readFileSync(gradlePath, "utf8");
const versionName = process.env.VERSION_NAME || "";
const versionCode = process.env.VERSION_CODE || "";

if (!/^\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?$/.test(versionName)) {
  throw new Error("VERSION_NAME must look like 1.0.0");
}
if (!/^\d+$/.test(versionCode) || Number(versionCode) < 1) {
  throw new Error("VERSION_CODE must be a positive integer");
}

const defaultConfigMatch = source.match(/defaultConfig\s*\{[\s\S]*?\n\s*\}/);
if (!defaultConfigMatch) throw new Error("Could not locate defaultConfig in generated Android Gradle file");
let defaultConfig = defaultConfigMatch[0];
if (!/versionCode\s+\d+/.test(defaultConfig) || !/versionName\s+["'][^"']+["']/.test(defaultConfig)) {
  throw new Error("Generated Android project has an unexpected versionCode/versionName format");
}
defaultConfig = defaultConfig.replace(/versionCode\s+\d+/, "versionCode " + Number(versionCode));
defaultConfig = defaultConfig.replace(/versionName\s+["'][^"']+["']/, 'versionName "' + versionName + '"');
source = source.replace(defaultConfigMatch[0], defaultConfig);

const keystorePath = process.env.ANDROID_KEYSTORE_PATH;
if (keystorePath) {
  for (const key of ["ANDROID_KEYSTORE_PASSWORD", "ANDROID_KEY_ALIAS", "ANDROID_KEY_PASSWORD"]) {
    if (!process.env[key]) throw new Error("Missing " + key + " for Android release signing");
  }
  if (/signingConfigs\s*\{/.test(source)) {
    throw new Error("Unexpected existing signingConfigs block; refusing to patch ambiguously");
  }
  source = source.replace(/android\s*\{/, 'android {\n    signingConfigs {\n        release {\n            storeFile file(System.getenv("ANDROID_KEYSTORE_PATH"))\n            storePassword System.getenv("ANDROID_KEYSTORE_PASSWORD")\n            keyAlias System.getenv("ANDROID_KEY_ALIAS")\n            keyPassword System.getenv("ANDROID_KEY_PASSWORD")\n        }\n    }');
  const releaseBlock = /buildTypes\s*\{\s*release\s*\{/;
  if (!releaseBlock.test(source)) throw new Error("Could not locate release buildType");
  source = source.replace(releaseBlock, match => match + "\n            signingConfig signingConfigs.release");
}

writeFileSync(gradlePath, source);
console.log("Configured Android release " + versionName + " (code " + versionCode + "); signing: " + (keystorePath ? "enabled" : "not configured") + ".");
