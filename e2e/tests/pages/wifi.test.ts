import { expectTextOnPage, openAndLogIn, openWifiSettings, readWifiSave, saveWifiSettings, type GuestRadio, type Radio } from '../../harness/app';
import { baseOutput, test, expect } from '../../harness/app-test';
import { clickById, waitForId } from '../../harness/flutter';
import { pattern, wifiBandIdentifierKey } from '../../harness/selectors';

test('Incredible Wi-Fi shows the networks of the base in simple mode, advanced mode and the guest card, and its save is answered and shows its success', async ({
  page,
  mock,
}) => {
  const radios = baseOutput('wirelessap/GetRadioInfo').radios as Radio[];
  const guestRadios = baseOutput('guestnetwork/GetGuestRadioSettings').radios as GuestRadio[];

  await openAndLogIn(page);
  await openWifiSettings(page);
  await expectTextOnPage(page, radios[0].settings.ssid);

  await clickById(page, 'wifi-quick-setup');
  for (const radio of radios) {
    await waitForId(page, pattern(`wifi-name-${wifiBandIdentifierKey(radio.radioID)}` as const));
    await expectTextOnPage(page, radio.settings.ssid);
  }

  await clickById(page, 'wifi-guest-enable');
  await waitForId(page, 'wifi-guest-name');
  await expectTextOnPage(page, guestRadios[0].guestSSID);

  await saveWifiSettings(page);

  const { radios: sent, guest } = await readWifiSave(mock);
  expect(sent.map((radio) => radio.radioID).sort(), 'the save sends every band').toEqual(radios.map((radio) => radio.radioID).sort());
  expect(guest.isGuestNetworkEnabled, 'the save turns the guest network on').toBe(true);
  await expectTextOnPage(page, 'Changes saved', 60_000);
});
