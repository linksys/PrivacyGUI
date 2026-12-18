import { baseNames, finishPnp, keepPnpWifiDefaults, logInToPnp, openApp, requestOf, writeCalls } from '../../../harness/app';
import { test, expect } from '../../../harness/app-test';
import { clickById, waitForId } from '../../../harness/flutter';
import { TRANSACTION_ACTION, actionBaseName, type JnapCall } from '../../../harness/jnap-mock';
import { primaryWifiPassword, seedAutoMasterFinished, seedFactoryReset } from './pnp-seeds';

test('on an unconfigured router the save sets the router to Master and the admin password to the Wi-Fi password', async ({ page, mock }) => {
  seedFactoryReset(mock);

  await openApp(page);
  await clickById(page, 'pnp-admin-continue');
  await keepPnpWifiDefaults(page);

  await expect.poll(() => writeCalls(mock).length, { message: 'the save is sent' }).toBeGreaterThan(0);
  const [save] = writeCalls(mock);
  expect(save.action, 'the save is a transaction').toBe(TRANSACTION_ACTION);
  const transaction = save.request as JnapCall[];
  expect(baseNames(transaction), 'the save sets the device mode and the admin password').toEqual([
    'guestnetwork/SetGuestRadioSettings',
    'firmwareupdate/SetFirmwareUpdateSettings',
    'nodes/smartmode/SetDeviceMode',
    'core/SetAdminPassword',
  ]);
  expect(requestOf(transaction, 'nodes/smartmode/SetDeviceMode'), 'SetDeviceMode sets Master').toEqual({ mode: 'Master' });
  expect(requestOf(transaction, 'core/SetAdminPassword')?.adminPassword, 'the admin password becomes the Wi-Fi password').toBe(
    primaryWifiPassword(),
  );

  await finishPnp(page);

  expect(
    writeCalls(mock).map((call) => actionBaseName(call.action)),
    'after the save, the acknowledgement goes on its own, once the router is Master',
  ).toEqual(['core/Transaction', 'nodes/setup/SetUserAcknowledgedAutoConfiguration']);
});

test('when Auto Master has made the router Master since PnP read its mode, the save holds no SetDeviceMode', async ({ page, mock }) => {
  seedFactoryReset(mock);

  await openApp(page);
  await waitForId(page, 'pnp-admin-continue', 60_000);
  seedAutoMasterFinished(mock);
  await clickById(page, 'pnp-admin-continue');
  await logInToPnp(page, primaryWifiPassword());
  await keepPnpWifiDefaults(page);

  await expect.poll(() => writeCalls(mock).length, { message: 'the save is sent' }).toBeGreaterThan(0);
  const [save] = writeCalls(mock);
  expect(save.action, 'the save is a transaction').toBe(TRANSACTION_ACTION);
  expect(baseNames(save.request as JnapCall[]), 'the save holds no SetDeviceMode, and acknowledges the setup').toEqual([
    'guestnetwork/SetGuestRadioSettings',
    'firmwareupdate/SetFirmwareUpdateSettings',
    'nodes/setup/SetUserAcknowledgedAutoConfiguration',
  ]);

  await finishPnp(page);

  expect(writeCalls(mock), 'PnP sends one write call').toHaveLength(1);
});
