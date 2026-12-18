import {
  editWifiName,
  editWifiPassword,
  expectRadiosUnchanged,
  openAndLogIn,
  openWifiSettings,
  readWifiSave,
  saveWifiSettings,
  type GuestRadio,
  type Radio,
} from '../../harness/app';
import { recordedAnswer, recordedOutput, test, expect } from '../../harness/app-test';
import { clickById, waitForId } from '../../harness/flutter';
import type { JnapMock } from '../../harness/jnap-mock';

const NEW_GUEST_NAME = 'E2E Guest Network';
const NEW_GUEST_PASSWORD = 'e2e-guest-pass-1';

function seedGuestNetwork(mock: JnapMock, isGuestNetworkEnabled: boolean): void {
  const { action, answer } = recordedAnswer('guestnetwork/GetGuestRadioSettings');
  mock.seed({ [action]: { ...answer, output: { ...answer.output, isGuestNetworkEnabled } } });
}

function expectMainUnchanged(radios: Radio[]): void {
  const recordedRadios = recordedOutput('wirelessap/GetRadioInfo').radios as Radio[];
  expect(radios.map((r) => r.radioID).sort(), 'every band is sent').toEqual(recordedRadios.map((r) => r.radioID).sort());
  expectRadiosUnchanged(radios, recordedRadios);
}

test('turning guest Wi-Fi on saves it on with the new name and password, and leaves the main network as it was', async ({ page, mock }) => {
  const recordedGuestRadios = recordedOutput('guestnetwork/GetGuestRadioSettings').radios as GuestRadio[];
  seedGuestNetwork(mock, false);

  await openAndLogIn(page);
  await openWifiSettings(page);
  await clickById(page, 'wifi-guest-enable');
  await editWifiName(page, 'wifi-guest-name', NEW_GUEST_NAME);
  await editWifiPassword(page, 'wifi-guest-password', NEW_GUEST_PASSWORD);
  await saveWifiSettings(page);

  const { radios, guest } = await readWifiSave(mock);
  expect(guest.isGuestNetworkEnabled, 'guest network on').toBe(true);
  expect(guest.radios.map((r) => r.radioID).sort(), 'every guest band is sent').toEqual(
    recordedGuestRadios.map((r) => r.radioID).sort(),
  );
  for (const radio of guest.radios) {
    expect(radio.guestSSID, `${radio.radioID} guest name`).toBe(NEW_GUEST_NAME);
    expect(radio.guestWPAPassphrase, `${radio.radioID} guest password`).toBe(NEW_GUEST_PASSWORD);
  }
  expectMainUnchanged(radios);
});

test('turning guest Wi-Fi off saves it off, and leaves the main network as it was', async ({ page, mock }) => {
  seedGuestNetwork(mock, true);

  await openAndLogIn(page);
  await openWifiSettings(page);
  await waitForId(page, 'wifi-guest-name');
  await clickById(page, 'wifi-guest-enable');
  await saveWifiSettings(page);

  const { radios, guest } = await readWifiSave(mock);
  expect(guest.isGuestNetworkEnabled, 'guest network off').toBe(false);
  expectMainUnchanged(radios);
});
