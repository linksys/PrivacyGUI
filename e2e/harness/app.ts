import { expect, type Page } from '@playwright/test';
import { clickById, fillById, waitForFlutterReady, waitForId } from './flutter';
import { APP_ORIGIN, MOCK_ADMIN_PASSWORD } from './fixtures';
import { TRANSACTION_ACTION, actionBaseName, type JnapCall, type JnapMock } from './jnap-mock';
import { isWriteCall } from './requests';
import { pattern } from './selectors';

export async function openAndLogIn(page: Page, { origin = APP_ORIGIN, password = MOCK_ADMIN_PASSWORD } = {}): Promise<void> {
  await page.goto(origin);
  await waitForFlutterReady(page);
  await fillById(page, 'login-password', password);
  await clickById(page, 'login-submit');
  await waitForId(page, 'dashboard-devices', 60_000);
}

export async function openWifiSettings(page: Page): Promise<void> {
  await clickById(page, pattern('nav-menu'));
  await clickById(page, 'menu-incredible-wifi');
  await waitForId(page, 'wifi-quick-setup', 60_000);
}

export async function openInternetSettings(page: Page): Promise<void> {
  await clickById(page, pattern('nav-menu'));
  await clickById(page, 'menu-advanced-settings');
  await clickById(page, 'advanced-settings-internet');
  await waitForId(page, 'internet-ipv4-edit', 60_000);
}

export function writeCalls(mock: JnapMock): JnapCall[] {
  return mock.calls.filter((call) =>
    call.action === TRANSACTION_ACTION
      ? (call.request as JnapCall[]).some((item) => isWriteCall(item.action, item.request))
      : isWriteCall(call.action, call.request),
  );
}

export function findAction(transaction: JnapCall[], baseName: string): JnapCall | undefined {
  return transaction.find((entry) => actionBaseName(entry.action) === baseName);
}

export async function expectTextOnPage(page: Page, text: string): Promise<void> {
  const host = page.locator('flt-semantics-host');
  await expect
    .poll(async () => (await host.ariaSnapshot()).includes(text), { timeout: 30_000, message: `the page shows "${text}"` })
    .toBe(true);
}
