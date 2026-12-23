import {
  editWifiName,
  editWifiPassword,
  expectTextOnPage,
  openAndLogIn,
  openWifiSettings,
  readWifiSave,
  saveWifiSettings,
  writeCalls,
  type GuestRadio,
  type Radio,
} from '../../harness/app';
import { recordedOutput, test, expect } from '../../harness/app-test';
import { clickById, waitForId } from '../../harness/flutter';
import { byId, pattern } from '../../harness/selectors';

const NEW_NAME = 'E2E Pilot Network';
const NEW_PASSWORD = 'e2e-pilot-pass-1';

test('changing the Wi-Fi name and password in simple mode saves them on every band', async ({ page, mock }) => {
  const recordedRadios = recordedOutput('wirelessap/GetRadioInfo').radios as Radio[];
  const recordedGuest = recordedOutput('guestnetwork/GetGuestRadioSettings');
  const recordedGuestRadios = recordedGuest.radios as GuestRadio[];

  await openAndLogIn(page);
  await openWifiSettings(page);
  await editWifiName(page, 'wifi-simple-name', NEW_NAME);
  await editWifiPassword(page, 'wifi-simple-password', NEW_PASSWORD);
  await saveWifiSettings(page);

  const { radios, guest } = await readWifiSave(mock);
  expect(radios.map((r) => r.radioID).sort(), 'every band is sent').toEqual(recordedRadios.map((r) => r.radioID).sort());
  for (const radio of radios) {
    expect(radio.settings.ssid, `${radio.radioID} name`).toBe(NEW_NAME);
    expect(radio.settings.wpaPersonalSettings?.passphrase, `${radio.radioID} password`).toBe(NEW_PASSWORD);
  }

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
