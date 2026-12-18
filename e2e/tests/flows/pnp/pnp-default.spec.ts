import { baseNames, finishPnp, keepPnpWifiDefaults, logInToPnp, openApp, requestOf, writeCalls } from '../../../harness/app';
import { test, expect } from '../../../harness/app-test';
import { TRANSACTION_ACTION, type JnapCall } from '../../../harness/jnap-mock';
import { bootToPnpValues, firmwareUpdatesCheckOnly, pnpReads, recordedOutput } from './pnp-seeds';

interface GuestRadio {
  radioID: string;
  broadcastGuestSSID: boolean;
  guestSSID: string;
  guestWPAPassphrase?: string;
}

test('the default path saves once, keeps the Wi-Fi, and runs from the first step to the Dashboard', async ({ page, mock }) => {
  const recordedFirmware = recordedOutput('firmwareupdate/GetFirmwareUpdateSettings');
  const recordedGuestRadios = recordedOutput('guestnetwork/GetGuestRadioSettings').radios as GuestRadio[];
  mock.seed({ ...bootToPnpValues(), ...pnpReads(), ...firmwareUpdatesCheckOnly() });

  await openApp(page);
  await logInToPnp(page);
  await keepPnpWifiDefaults(page);

  await expect.poll(() => writeCalls(mock).length, { message: 'the save is sent' }).toBeGreaterThan(0);
  const [save] = writeCalls(mock);
  expect(save.action, 'the save is a transaction').toBe(TRANSACTION_ACTION);
  const transaction = save.request as JnapCall[];
  expect(
    baseNames(transaction),
    'the save writes the guest network, the firmware update policy and the acknowledgement, and nothing else',
  ).toEqual(['guestnetwork/SetGuestRadioSettings', 'firmwareupdate/SetFirmwareUpdateSettings', 'nodes/setup/SetUserAcknowledgedAutoConfiguration']);

  const firmware = requestOf(transaction, 'firmwareupdate/SetFirmwareUpdateSettings')!;
  expect(firmware.updatePolicy, 'firmware updates install by themselves').toBe('AutomaticallyCheckAndInstall');
  expect(firmware.autoUpdateWindow, 'firmware update window').toEqual(recordedFirmware.autoUpdateWindow);

  const guest = requestOf(transaction, 'guestnetwork/SetGuestRadioSettings') as { isGuestNetworkEnabled: boolean; radios: GuestRadio[] };
  expect(guest.isGuestNetworkEnabled, "the guest step's default leaves the guest network off").toBe(false);
  expect(guest.radios.map((r) => r.radioID).sort(), 'every guest band is sent').toEqual(recordedGuestRadios.map((r) => r.radioID).sort());
  for (const radio of guest.radios) {
    const before = recordedGuestRadios.find((r) => r.radioID === radio.radioID)!;
    expect(radio.guestSSID, `${radio.radioID} guest name`).toBe(before.guestSSID);
    expect(radio.guestWPAPassphrase, `${radio.radioID} guest password`).toBe(before.guestWPAPassphrase);
    expect(radio.broadcastGuestSSID, `${radio.radioID} guest broadcast`).toBe(before.broadcastGuestSSID);
  }

  await finishPnp(page);

  expect(writeCalls(mock), 'PnP sends one write call').toHaveLength(1);
});
