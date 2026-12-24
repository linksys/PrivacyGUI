import { expectTextOnPage, fillDhcpReservation, openAndLogIn, openDhcpReservations, openLocalNetworkSettings, writeCalls } from '../../harness/app';
import { baseOutput, test, expect } from '../../harness/app-test';
import { clickById, fillById, waitForId } from '../../harness/flutter';
import { actionBaseName, type JnapMock } from '../../harness/jnap-mock';
import { byId, dhcpReservationIdentifierKey, part, pattern } from '../../harness/selectors';

interface LanSettings {
  ipAddress: string;
  dhcpSettings: { firstClientIPAddress: string; lastClientIPAddress: string; reservations: unknown[] };
}

function lanWrites(mock: JnapMock): LanSettings[] {
  return writeCalls(mock)
    .filter((call) => actionBaseName(call.action) === 'router/SetLANSettings')
    .map((call) => call.request as LanSettings);
}

test('Local network shows the DHCP range of the base, and its save is answered and shows its success', async ({ page, mock }) => {
  const lan = baseOutput('router/GetLANSettings') as unknown as LanSettings;
  const newStart = lan.dhcpSettings.firstClientIPAddress.replace(/\d+$/, '50');

  await openAndLogIn(page);
  await openLocalNetworkSettings(page);
  await expectTextOnPage(page, `${lan.dhcpSettings.firstClientIPAddress} to ${lan.dhcpSettings.lastClientIPAddress}`);

  await fillById(page, part('local-network-pool-start', 'octet-3'), '50');
  await clickById(page, 'page-save');

  await expect
    .poll(() => lanWrites(mock)[0]?.dhcpSettings.firstClientIPAddress, { message: 'the save sends SetLANSettings with the new start of the DHCP range' })
    .toBe(newStart);
  await expectTextOnPage(page, 'Changes saved', 60_000);
});

test('DHCP Reservations lists none in the base, and a new reservation is saved, answered and listed once read back', async ({ page, mock }) => {
  const lan = baseOutput('router/GetLANSettings') as unknown as LanSettings;
  expect(lan.dhcpSettings.reservations, 'the base holds no reservation').toEqual([]);
  const reservation = { macAddress: '00:00:5E:00:53:01', ipAddress: lan.ipAddress.replace(/\d+$/, '60'), description: 'e2e-printer' };
  const row = pattern(`dhcp-reservation-item-${dhcpReservationIdentifierKey(reservation.macAddress)}` as const);

  await openAndLogIn(page);
  await openLocalNetworkSettings(page);
  await openDhcpReservations(page);

  await clickById(page, 'dhcp-reservation-add');
  await fillDhcpReservation(page, reservation);
  await clickById(page, 'page-save');

  await expect.poll(() => lanWrites(mock)[0]?.dhcpSettings.reservations, { message: 'the save sends the new reservation' }).toEqual([reservation]);
  await expect(byId(page, 'page-save'), 'Save turns off once the save is read back').toBeDisabled({ timeout: 60_000 });
  await waitForId(page, row);
});
