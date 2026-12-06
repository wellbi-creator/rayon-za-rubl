import sharp from "sharp";
import { mkdir } from "node:fs/promises";
import { resolve } from "node:path";

const root = process.cwd();
const source = resolve(root, "assets/app-icon.svg");
const outputDir = resolve(root, "ios/App/App/Assets.xcassets/AppIcon.appiconset");
await mkdir(outputDir, { recursive: true });
await sharp(source).resize(1024, 1024, { fit: "cover" }).png().toFile(resolve(outputDir, "AppIcon-512@2x.png"));
console.log("Generated iOS AppIcon-512@2x.png (1024x1024).");
