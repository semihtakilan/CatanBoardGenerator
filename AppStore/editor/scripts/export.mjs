// Exports the finished screenshots without clicking through the editor: opens it
// in a headless browser, presses "Export bundle" and writes the 6.9 inch iPhone
// set to ../marketing/<store locale>/NN-<label>.png.
//
//   pnpm dev --port 3311     (in another terminal)
//   pnpm export              (or: node scripts/export.mjs http://localhost:3311 ../marketing)
//
// First time only: pnpm exec playwright install chromium-headless-shell
import { chromium } from "playwright";
import { mkdir, readFile, rm, writeFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import JSZip from "jszip";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const url = process.argv[2] || "http://localhost:3311";
const out = path.resolve(process.argv[3] || path.join(root, "..", "marketing"));
const SIZE = "1320x2868";
// The editor's locale codes and the folder names App Store Connect uses.
const STORE_LOCALE = { en: "en-US", tr: "tr" };

const project = JSON.parse(await readFile(path.join(root, "app-store-screenshots.json"), "utf8"));
const names = project.slidesByDevice.iphone.map((slide) =>
  (slide.label?.en || slide.id).toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, ""),
);

const browser = await chromium.launch({ channel: "chromium-headless-shell" });
const page = await browser.newPage({ viewport: { width: 1800, height: 1100 } });
page.on("pageerror", (error) => console.log("page error:", error.message));
await page.goto(url, { waitUntil: "networkidle" });
await page.waitForTimeout(2500);
const [download] = await Promise.all([
  page.waitForEvent("download", { timeout: 600000 }),
  page.getByRole("button", { name: /Export bundle/ }).click(),
]);
const zip = await JSZip.loadAsync(await readFile(await download.path()));
await browser.close();

let written = 0;
for (const [name, file] of Object.entries(zip.files)) {
  const match = name.match(new RegExp(`^ios/iphone/${SIZE}/([^/]+)/(\\d+)-[^/]+\\.png$`));
  if (file.dir || !match) continue;
  const [, locale, number] = match;
  const folder = path.join(out, STORE_LOCALE[locale] || locale);
  if (number === "01") await rm(folder, { recursive: true, force: true });
  await mkdir(folder, { recursive: true });
  await writeFile(path.join(folder, `${number}-${names[Number(number) - 1]}.png`), await file.async("nodebuffer"));
  written += 1;
}
if (written !== names.length * project.locales.length) {
  console.error(`Expected ${names.length * project.locales.length} screenshots, wrote ${written}.`);
  process.exit(1);
}
console.log(`${written} screenshots in ${out}`);
