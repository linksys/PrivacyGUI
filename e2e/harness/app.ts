import { expect, type Page } from '@playwright/test';
import { clickById, fillById, waitForFlutterReady, waitForId } from './flutter';
import { APP_ORIGIN, MOCK_ADMIN_PASSWORD } from './fixtures';
import { TRANSACTION_ACTION, actionBaseName, type JnapCall, type JnapMock } from './jnap-mock';
import { isWriteCall } from './requests';
import { pattern, type Hook } from './selectors';

export interface Radio {
  radioID: string;
  settings: { ssid: string; security: string; wpaPersonalSettings?: { passphrase: string }; [field: string]: unknown };
}

export interface GuestRadio {
  radioID: string;
  broadcastGuestSSID: boolean;
  guestSSID: string;
  guestWPAPassphrase?: string;
}

export interface WifiSave {
  radios: Radio[];
  guest: { isGuestNetworkEnabled: boolean; radios: GuestRadio[] };
}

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

export async function editWifiName(page: Page, card: Hook, name: string): Promise<void> {
  await clickById(page, card);
  await fillById(page, 'wifi-ssid-name-input', name);
  await clickById(page, 'dialog-positive');
}

export async function editWifiPassword(page: Page, card: Hook, password: string): Promise<void> {
  await clickById(page, card);
  await fillById(page, 'wifi-password-input', password);
  await clickById(page, 'dialog-positive');
}

export async function saveWifiSettings(page: Page): Promise<void> {
  await clickById(page, 'page-save');
  await clickById(page, 'wifi-save-ok');
}

export async function readWifiSave(mock: JnapMock): Promise<WifiSave> {
  await expect.poll(() => writeCalls(mock).length, { message: 'the save is sent' }).toBeGreaterThan(0);
  const [save] = writeCalls(mock);
  expect(save.action, 'the save is a transaction').toBe(TRANSACTION_ACTION);
  const transaction = save.request as JnapCall[];
  const setRadio = findAction(transaction, 'wirelessap/SetRadioSettings');
  expect(setRadio, 'the transaction carries SetRadioSettings').toBeDefined();
  const setGuest = findAction(transaction, 'guestnetwork/SetGuestRadioSettings');
  expect(setGuest, 'the transaction carries SetGuestRadioSettings').toBeDefined();
  return {
    radios: (setRadio!.request as { radios: Radio[] }).radios,
    guest: setGuest!.request as WifiSave['guest'],
  };
}

export function expectRadiosUnchanged(sent: Radio[], recorded: Radio[]): void {
  for (const radio of sent) {
    const before = recorded.find((r) => r.radioID === radio.radioID)!;
    for (const [field, value] of Object.entries(before.settings)) {
      expect(radio.settings[field], `${radio.radioID} ${field} unchanged`).toEqual(value);
    }
  }
}

function findAction(transaction: JnapCall[], baseName: string): JnapCall | undefined {
  return transaction.find((entry) => actionBaseName(entry.action) === baseName);
}

export function writeCalls(mock: JnapMock): JnapCall[] {
  return mock.calls.filter((call) =>
    call.action === TRANSACTION_ACTION
      ? (call.request as JnapCall[]).some((item) => isWriteCall(item.action, item.request))
      : isWriteCall(call.action, call.request),
  );
}

export async function expectTextOnPage(page: Page, text: string): Promise<void> {
  const host = page.locator('flt-semantics-host');
  await expect
    .poll(async () => (await host.ariaSnapshot()).includes(text), { timeout: 30_000, message: `the page shows "${text}"` })
    .toBe(true);
}
