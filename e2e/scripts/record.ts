import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';
import { chromium } from '@playwright/test';
import { openAndLogIn } from '../harness/app';
import { clickById, waitForId } from '../harness/flutter';
import { BUILD_DIR } from '../harness/paths';
import { fetchFromRouter, installRecordingRoutes, type CaptureEntry } from '../harness/recorder';
import { pattern } from '../harness/selectors';

const origin = process.env.E2E_ROUTER_URL ?? 'https://192.168.1.1';
const password = process.env.E2E_ROUTER_PASSWORD;
const captureDir = process.env.E2E_CAPTURE_DIR ?? path.join(os.tmpdir(), 'privacygui-e2e-capture');
const settleMs = Number(process.env.E2E_RECORD_SETTLE_MS ?? 15_000);

async function main() {
  if (!password) throw new Error('record: set E2E_ROUTER_PASSWORD to the router admin password');
  if (!fs.existsSync(path.join(BUILD_DIR, 'index.html'))) throw new Error(`record: no build at ${BUILD_DIR}; run npm run build:app`);
  fs.mkdirSync(captureDir, { recursive: true, mode: 0o700 });
  const captureFile = path.join(captureDir, `capture-${new Date().toISOString().replace(/[:.]/g, '-')}.jsonl`);
  const entries: CaptureEntry[] = [];
  const capture = (entry: CaptureEntry) => {
    entries.push(entry);
    fs.appendFileSync(captureFile, `${JSON.stringify(entry)}\n`, { mode: 0o600 });
  };

  const browser = await chromium.launch({ channel: 'chrome', headless: true });
  const context = await browser.newContext({ ignoreHTTPSErrors: true, serviceWorkers: 'block', viewport: { width: 1280, height: 800 } });
  await installRecordingRoutes(context, { origin, buildDir: BUILD_DIR, upstream: fetchFromRouter, capture });
  const page = await context.newPage();
  try {
    await openAndLogIn(page, { origin, password });
    await page.waitForTimeout(settleMs);
    await clickById(page, pattern('nav-menu'));
    await clickById(page, 'menu-incredible-wifi');
    await waitForId(page, 'wifi-quick-setup', 60_000);
    await page.waitForTimeout(settleMs);
  } finally {
    await browser.close();
  }

  const jnap = entries.filter((e) => e.kind === 'jnap').length;
  const http = entries.filter((e) => e.kind === 'http').length;
  console.log(`record: ${jnap} JNAP calls, ${http} other GETs -> ${captureFile}`);
  for (const entry of entries) {
    if (entry.kind === 'blocked') console.log(`  blocked: ${entry.action ?? `${entry.method} ${new URL(entry.url).pathname}`}`);
    if (entry.kind === 'failed') console.log(`  failed: ${entry.action ?? `${entry.method} ${new URL(entry.url).pathname}`}: ${entry.error}`);
  }
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
