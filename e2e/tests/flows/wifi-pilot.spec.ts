import { expectTextOnPage, openAndLogIn, writeCalls } from '../../harness/app';
import { recordedData, test, expect } from '../../harness/app-test';
import { clickById, fillById, waitForId } from '../../harness/flutter';
import { TRANSACTION_ACTION, actionBaseName, type JnapCall } from '../../harness/jnap-mock';
import { byId, pattern } from '../../harness/selectors';

const NEW_NAME = 'E2E Pilot Network';
const NEW_PASSWORD = 'e2e-pilot-pass-1';

interface Radio {
  radioID: string;
  settings: { ssid: string; wpaPersonalSettings?: { passphrase: string } };
}

interface GuestRadio {
  radioID: string;
  broadcastGuestSSID: boolean;
  guestSSID: string;
  guestWPAPassphrase?: string;
}

function recordedOutput(baseName: string): Record<string, unknown> {
  const entry = Object.entries(recordedData).find(([action]) => actionBaseName(action) === baseName);
  if (!entry?.[1].output) throw new Error(`the recorded data has no ${baseName}`);
  return entry[1].output;
}

function findAction(transaction: JnapCall[], baseName: string): JnapCall | undefined {
  return transaction.find((entry) => actionBaseName(entry.action) === baseName);
}

test('changing the Wi-Fi name and password in simple mode saves them on every band', async ({ page, mock }) => {
  const recordedRadios = recordedOutput('wirelessap/GetRadioInfo').radios as Radio[];
  const recordedGuest = recordedOutput('guestnetwork/GetGuestRadioSettings');
  const recordedGuestRadios = recordedGuest.radios as GuestRadio[];

  await openAndLogIn(page);
  await clickById(page, pattern('nav-menu'));
  await clickById(page, 'menu-incredible-wifi');
  await clickById(page, 'wifi-simple-name');
  await fillById(page, 'wifi-ssid-name-input', NEW_NAME);
  await clickById(page, 'dialog-positive');
  await clickById(page, 'wifi-simple-password');
  await fillById(page, 'wifi-password-input', NEW_PASSWORD);
  await clickById(page, 'dialog-positive');
  await clickById(page, 'page-save');
  await clickById(page, 'wifi-save-ok');

  await expect.poll(() => writeCalls(mock).length).toBeGreaterThan(0);
  const [save] = writeCalls(mock);
  expect(save.action, 'the save is a transaction').toBe(TRANSACTION_ACTION);
  const transaction = save.request as JnapCall[];

  const setRadio = findAction(transaction, 'wirelessap/SetRadioSettings');
  expect(setRadio, 'the transaction carries SetRadioSettings').toBeDefined();
  const radios = (setRadio!.request as { radios: Radio[] }).radios;
  expect(radios.map((r) => r.radioID).sort(), 'every band is sent').toEqual(recordedRadios.map((r) => r.radioID).sort());
  for (const radio of radios) {
    expect(radio.settings.ssid, `${radio.radioID} name`).toBe(NEW_NAME);
    expect(radio.settings.wpaPersonalSettings?.passphrase, `${radio.radioID} password`).toBe(NEW_PASSWORD);
  }

  const setGuest = findAction(transaction, 'guestnetwork/SetGuestRadioSettings');
  expect(setGuest, 'the transaction carries SetGuestRadioSettings').toBeDefined();
  const guest = setGuest!.request as { isGuestNetworkEnabled: boolean; radios: GuestRadio[] };
  expect(guest.isGuestNetworkEnabled, 'guest network on/off').toBe(recordedGuest.isGuestNetworkEnabled);
  expect(guest.radios.map((r) => r.radioID).sort(), 'every guest band is sent').toEqual(
    recordedGuestRadios.map((r) => r.radioID).sort(),
  );
  for (const radio of guest.radios) {
    const before = recordedGuestRadios.find((r) => r.radioID === radio.radioID)!;
    expect(radio.guestSSID, `${radio.radioID} guest name`).toBe(before.guestSSID);
    expect(radio.guestWPAPassphrase, `${radio.radioID} guest password`).toBe(before.guestWPAPassphrase);
    expect(radio.broadcastGuestSSID, `${radio.radioID} guest broadcast`).toBe(before.broadcastGuestSSID);
  }

  await clickById(page, 'wifi-new-qr-close');
  await byId(page, 'wifi-new-qr-close').waitFor({ state: 'detached' });
  await clickById(page, pattern('nav-home'));
  await waitForId(page, 'dashboard-devices');
  await expectTextOnPage(page, NEW_NAME);

  expect(writeCalls(mock), 'the save sends one write call').toHaveLength(1);
});
