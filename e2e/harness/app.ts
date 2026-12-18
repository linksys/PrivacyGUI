import { expect, type Page } from '@playwright/test';
import { clickById, fillById, waitForFlutterReady, waitForId } from './flutter';
import { APP_ORIGIN, MOCK_ADMIN_PASSWORD } from './fixtures';
import { TRANSACTION_ACTION, actionBaseName, type JnapCall, type JnapMock } from './jnap-mock';
import { isWriteCall } from './requests';
import { pattern } from './selectors';

export async function openApp(page: Page, origin = APP_ORIGIN): Promise<void> {
  await page.goto(origin);
  await waitForFlutterReady(page);
}

export async function openAndLogIn(page: Page, { origin = APP_ORIGIN, password = MOCK_ADMIN_PASSWORD } = {}): Promise<void> {
  await openApp(page, origin);
  await fillById(page, 'login-password', password);
  await clickById(page, 'login-submit');
  await waitForId(page, 'dashboard-devices', 60_000);
}

export async function openWifiSettings(page: Page): Promise<void> {
  await clickById(page, pattern('nav-menu'));
  await clickById(page, 'menu-incredible-wifi');
  await waitForId(page, 'wifi-quick-setup', 60_000);
}

export async function logInToPnp(page: Page, password = MOCK_ADMIN_PASSWORD): Promise<void> {
  await fillById(page, 'pnp-admin-password', password);
  await clickById(page, 'pnp-admin-login');
}

export async function keepPnpWifiDefaults(page: Page): Promise<void> {
  await waitForId(page, 'pnp-wifi-ssid-all', 60_000);
  await clickById(page, 'pnp-step-next');
  await waitForId(page, 'pnp-guest-enabled');
  await clickById(page, 'pnp-step-next');
  await waitForId(page, 'pnp-night-mode-enabled');
  await clickById(page, 'pnp-step-next');
}

export async function finishPnp(page: Page): Promise<void> {
  await waitForId(page, 'pnp-add-nodes', 60_000);
  await clickById(page, 'pnp-step-next');
  await waitForId(page, 'pnp-wifi-ready-done', 60_000);
  await clickById(page, 'pnp-wifi-ready-done');
  await waitForId(page, 'dashboard-devices', 60_000);
}

export function writeCalls(mock: JnapMock): JnapCall[] {
  return mock.calls.filter((call) =>
    call.action === TRANSACTION_ACTION
      ? (call.request as JnapCall[]).some((item) => isWriteCall(item.action, item.request))
      : isWriteCall(call.action, call.request),
  );
}

export function baseNames(transaction: JnapCall[]): string[] {
  return transaction.map((item) => actionBaseName(item.action));
}

export function requestOf(transaction: JnapCall[], baseName: string): Record<string, unknown> | undefined {
  return transaction.find((item) => actionBaseName(item.action) === baseName)?.request as Record<string, unknown> | undefined;
}

export async function expectTextOnPage(page: Page, text: string): Promise<void> {
  const host = page.locator('flt-semantics-host');
  await expect
    .poll(async () => (await host.ariaSnapshot()).includes(text), { timeout: 30_000, message: `the page shows "${text}"` })
    .toBe(true);
}
