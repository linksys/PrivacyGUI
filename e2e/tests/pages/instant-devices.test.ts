import { expectTextOnPage, openAndLogIn, openInstantDevices } from '../../harness/app';
import { baseOutput, test, expect } from '../../harness/app-test';
import { clickById, waitForId } from '../../harness/flutter';
import { actionBaseName } from '../../harness/jnap-mock';
import { macIdentifierKey, pattern } from '../../harness/selectors';

interface Device {
  friendlyName: string;
  knownInterfaces: { macAddress: string }[];
  connections: unknown[];
  isAuthority?: boolean;
}

test('Instant Devices lists the online device of the base and opens its detail, and the app asks the router to refresh the wireless signals', async ({
  page,
  mock,
}) => {
  const devices = baseOutput('devicelist/GetDevices').devices as Device[];
  const online = devices.find((device) => !device.isAuthority && device.connections.length > 0)!;
  const key = macIdentifierKey(online.knownInterfaces[0].macAddress);
  const refreshes = () => mock.calls.filter((call) => actionBaseName(call.action) === 'nodes/networkconnections/RefreshNodesWirelessNetworkConnections').length;

  await openAndLogIn(page);
  await openInstantDevices(page);
  await waitForId(page, pattern(`device-list-item-${key}` as const));
  await expectTextOnPage(page, online.friendlyName);
  await expect.poll(refreshes, { message: 'the list asks the router to refresh the wireless signals' }).toBeGreaterThan(0);

  const beforeDetail = refreshes();
  await clickById(page, pattern(`device-list-item-${key}` as const));
  await waitForId(page, 'device-detail-edit');
  await expectTextOnPage(page, online.friendlyName);
  await expect.poll(refreshes, { message: 'the detail of a wireless device asks for a refresh too' }).toBeGreaterThan(beforeDetail);
});
