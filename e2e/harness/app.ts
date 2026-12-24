import { expect, type Page } from '@playwright/test';
import { clickById, fillById, scrollToId, waitForFlutterReady, waitForId } from './flutter';
import { APP_ORIGIN, MOCK_ADMIN_PASSWORD } from './fixtures';
import { TRANSACTION_ACTION, actionBaseName, type JnapCall, type JnapMock } from './jnap-mock';
import { isWriteCall } from './requests';
import { byId, part, pattern, type Hook } from './selectors';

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

export async function openInternetSettings(page: Page): Promise<void> {
  await clickById(page, pattern('nav-menu'));
  await clickById(page, 'menu-advanced-settings');
  await clickById(page, 'advanced-settings-internet');
  await waitForId(page, 'internet-ipv4-edit', 60_000);
}

export async function chooseInternetConnectionType(page: Page, key: string): Promise<void> {
  await clickById(page, 'internet-ipv4-edit');
  await clickById(page, 'internet-connection-type');
  await clickById(page, part('internet-connection-type', `item-${key}`));
}

export async function saveInternetSettings(page: Page): Promise<void> {
  await clickById(page, 'page-save');
  await clickById(page, 'internet-restart-confirm');
}

export async function openAppsAndGaming(page: Page): Promise<void> {
  await clickById(page, pattern('nav-menu'));
  await clickById(page, 'menu-advanced-settings');
  await clickById(page, 'advanced-settings-apps-gaming');
  await waitForId(page, 'ddns-provider', 60_000);
}

export async function openInstantDevices(page: Page): Promise<void> {
  await clickById(page, pattern('nav-menu'));
  await clickById(page, 'menu-instant-devices');
  await waitForId(page, 'device-refresh', 60_000);
}

export async function openInstantSafety(page: Page): Promise<void> {
  await clickById(page, pattern('nav-menu'));
  await clickById(page, 'menu-instant-safety');
  await waitForId(page, 'instant-safety-enable', 60_000);
}

// The DHCP server fields show only once the page has read the settings, which turn DHCP on.
export async function openLocalNetworkSettings(page: Page): Promise<void> {
  await clickById(page, pattern('nav-menu'));
  await clickById(page, 'menu-advanced-settings');
  await clickById(page, 'advanced-settings-local-network');
  await clickById(page, 'local-network-tab-dhcp-server');
  await waitForId(page, 'local-network-dhcp-reservations', 60_000);
}

export async function openDhcpReservations(page: Page): Promise<void> {
  await scrollToId(page, 'local-network-dhcp-reservations');
  await clickById(page, 'local-network-dhcp-reservations');
  await waitForId(page, 'dhcp-reservation-add');
}

export async function fillDhcpReservation(page: Page, reservation: { macAddress: string; ipAddress: string; description: string }): Promise<void> {
  await fillById(page, 'dhcp-reservation-name', reservation.description);
  await fillById(page, part('dhcp-reservation-ip', 'octet-3'), reservation.ipAddress.split('.')[3]);
  await fillById(page, 'dhcp-reservation-mac', reservation.macAddress);
  await clickById(page, 'dialog-positive');
  await byId(page, 'dhcp-reservation-name').waitFor({ state: 'detached' });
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

export function findAction(transaction: JnapCall[], baseName: string): JnapCall | undefined {
  return transaction.find((entry) => actionBaseName(entry.action) === baseName);
}

export function requestOf(transaction: JnapCall[], baseName: string): Record<string, unknown> | undefined {
  return findAction(transaction, baseName)?.request as Record<string, unknown> | undefined;
}

export function baseNames(transaction: JnapCall[]): string[] {
  return transaction.map((item) => actionBaseName(item.action));
}

export async function expectTextOnPage(page: Page, text: string, timeout = 30_000): Promise<void> {
  const host = page.locator('flt-semantics-host');
  await expect.poll(async () => (await host.ariaSnapshot()).includes(text), { timeout, message: `the page shows "${text}"` }).toBe(true);
}
