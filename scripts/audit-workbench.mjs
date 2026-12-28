import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { chromium } from "playwright-core";

const DOCS = path.join(process.cwd(), "docs");
const MIME = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".png": "image/png",
  ".svg": "image/svg+xml",
  ".json": "application/json"
};

const server = http.createServer((req, res) => {
  const cleanUrl = (req.url || "/").split("?")[0];
  const filePath = path.join(DOCS, cleanUrl === "/" ? "index.html" : cleanUrl);
  if (!fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
    res.writeHead(404);
    res.end("Not Found");
    return;
  }
  const ext = path.extname(filePath);
  res.writeHead(200, { "Content-Type": MIME[ext] || "application/octet-stream" });
  fs.createReadStream(filePath).pipe(res);
});

await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
const { port } = server.address();
const url = `http://127.0.0.1:${port}/`;

const browser = await chromium.launch({ headless: true, executablePath: "/usr/bin/google-chrome", args: ["--no-sandbox", "--disable-setuid-sandbox", "--disable-dev-shm-usage", "--disable-gpu", "--headless=new"] });
const report = {};

for (const [label, viewport] of [["desktop", { width: 1440, height: 900 }], ["mobile", { width: 390, height: 844 }]]) {
  const context = await browser.newContext({ viewport });
  const page = await context.newPage();
  const consoleErrors = [];
  const pageErrors = [];
  const failedRequests = [];

  page.on("console", (msg) => {
    if (msg.type() === "error") consoleErrors.push(msg.text());
  });
  page.on("pageerror", (err) => pageErrors.push(String(err)));
  page.on("requestfailed", (req) => failedRequests.push(`${req.url()} (${req.failure()?.errorText})`));
  page.on("response", (res) => {
    if (res.status() >= 400) failedRequests.push(`${res.url()} (HTTP ${res.status()})`);
  });

  await page.goto(url, { waitUntil: "load" });

  // Check broken images
  const brokenImages = await page.evaluate(() =>
    Array.from(document.querySelectorAll("img")).filter((img) => !img.complete || img.naturalWidth === 0).length
  );

  // Exercise all 5 tabs & interactive controls
  const tabOverflows = {};
  const tabs = ["cred-desk", "anon-gate", "flap-launch", "stealth-vaults", "evidence"];
  for (const t of tabs) {
    await page.click(`button[data-tab="${t}"]`);
    if (t === "cred-desk") {
      await page.click("#btn-verify-entry-proof");
      await page.click("#btn-mint-preview");
    } else if (t === "anon-gate") {
      await page.click("#btn-enter-0");
      await page.click("#btn-enter-1");
      await page.click("#btn-enter-2");
      await page.click("#btn-replay-attack");
      await page.click("#btn-tamper-attack");
    } else if (t === "flap-launch") {
      await page.click("#btn-exec-launch");
    } else if (t === "stealth-vaults") {
      await page.click("#btn-claim-tranche"); // triggers CliffNotReached
      await page.click("#btn-warp-cliff");
      await page.click("#btn-frontrun-test");
      await page.click("#btn-claim-tranche");
      await page.click("#btn-double-claim-test");
      await page.click("#btn-sim-trade");
      await page.click("#btn-snapshot-epoch");
      await page.click("#btn-claim-yield");
      await page.click("#btn-replay-yield");
    }
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
    tabOverflows[t] = overflow;
  }

  report[label] = {
    viewport,
    consoleErrors,
    pageErrors,
    failedRequests,
    brokenImages,
    tabOverflows
  };
  await context.close();
}

await browser.close();
server.close();
console.log(JSON.stringify(report, null, 2));

const anyFail = Object.values(report).some(
  (r) =>
    r.consoleErrors.length > 0 ||
    r.pageErrors.length > 0 ||
    r.failedRequests.length > 0 ||
    r.brokenImages > 0 ||
    Object.values(r.tabOverflows).some((px) => px > 0)
);
if (anyFail) process.exit(1);
