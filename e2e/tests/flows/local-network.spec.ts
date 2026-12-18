import type { Page } from '@playwright/test';
import { expectTextOnPage, openAndLogIn, openLocalNetworkSettings, writeCalls } from '../../harness/app';
import { recordedOutput, test, expect } from '../../harness/app-test';
import { clickById, fillById, pressById, scrollToId, waitForId } from '../../harness/flutter';
import { actionBaseName, type JnapMock } from '../../harness/jnap-mock';
import { byId, pattern } from '../../harness/selectors';

const DOCUMENTATION_MAC = '00:00:5E:00:53:01';

interface Reservation {
  macAddress: string;
  ipAddress: string;
  description: string;
}

interface LanSettings {
  ipAddress: string;
  networkPrefixLength: number;
  dhcpSettings: { firstClientIPAddress: string; lastClientIPAddress: string; reservations: Reservation[] };
}

function recordedLan(): LanSettings {
  const lan = recordedOutput('router/GetLANSettings') as unknown as LanSettings;
  if (lan.networkPrefixLength !== 24) throw new Error('the recorded LAN is not a /24, which these specs assume');
  return lan;
}

function octets(ip: string): number[] {
  return ip.split('.').map(Number);
}

function withOctet(ip: string, index: number, value: number): string {
  return octets(ip)
    .map((octet, i) => (i === index ? value : octet))
    .join('.');
}

function lanWrites(mock: JnapMock): LanSettings[] {
  return writeCalls(mock)
    .filter((call) => actionBaseName(call.action) === 'router/SetLANSettings')
    .map((call) => call.request as LanSettings);
}

function writtenActions(mock: JnapMock): string[] {
  return writeCalls(mock).map((call) => actionBaseName(call.action));
}

function reservationKey(reservation: Reservation): string {
  return reservation.macAddress.toLowerCase().replaceAll(':', '-');
}

async function settle(page: Page): Promise<void> {
  await expect(byId(page, 'page-save'), 'Save turns off once the save is read back').toBeDisabled();
}

async function openReservations(page: Page): Promise<void> {
  await scrollToId(page, 'local-network-dhcp-reservations');
  await clickById(page, 'local-network-dhcp-reservations');
  await waitForId(page, 'dhcp-reservation-add');
}

async function fillReservation(page: Page, reservation: Reservation): Promise<void> {
  await fillById(page, 'dhcp-reservation-name', reservation.description);
  await fillById(page, pattern('dhcp-reservation-ip-octet-3'), String(octets(reservation.ipAddress)[3]));
  await fillById(page, 'dhcp-reservation-mac', reservation.macAddress);
  await clickById(page, 'dialog-positive');
  await byId(page, 'dhcp-reservation-name').waitFor({ state: 'detached' });
}

test('changing the LAN IP sends the new address in SetLANSettings', async ({ page, mock }) => {
  const recorded = recordedLan();
  const newLastOctet = octets(recorded.ipAddress)[3] + 1;

  await openAndLogIn(page);
  await openLocalNetworkSettings(page);
  await clickById(page, 'local-network-tab-lan-ip');
  await fillById(page, pattern('local-network-ip-address-octet-3'), String(newLastOctet));
  await clickById(page, 'page-save');

  await expect
    .poll(() => lanWrites(mock)[0]?.ipAddress, { message: 'SetLANSettings carries the new LAN IP' })
    .toBe(withOctet(recorded.ipAddress, 3, newLastOctet));
  await settle(page);
  expect(writtenActions(mock), 'the save sends SetLANSettings, once').toEqual(['router/SetLANSettings']);
});

test('a DHCP range outside the LAN cannot be saved, and a valid one is sent in SetLANSettings', async ({ page, mock }) => {
  const recorded = recordedLan();
  const { firstClientIPAddress, lastClientIPAddress } = recorded.dhcpSettings;
  const poolSize = octets(lastClientIPAddress)[3] - octets(firstClientIPAddress)[3];
  const newStart = withOctet(firstClientIPAddress, 3, octets(firstClientIPAddress)[3] - 50);

  await openAndLogIn(page);
  await openLocalNetworkSettings(page);
  await fillById(page, pattern('local-network-pool-start-octet-3'), String(octets(newStart)[3]));
  await expect(byId(page, 'page-save'), 'a DHCP range inside the LAN can be saved').toBeEnabled();
  await fillById(page, pattern('local-network-pool-start-octet-2'), String(octets(newStart)[2] + 1));
  await expect(byId(page, 'page-save'), 'a DHCP range outside the LAN cannot be saved').toBeDisabled();
  await fillById(page, pattern('local-network-pool-start-octet-2'), String(octets(newStart)[2]));
  await clickById(page, 'page-save');

  await expect
    .poll(
      () => {
        const dhcp = lanWrites(mock)[0]?.dhcpSettings;
        return dhcp && { first: dhcp.firstClientIPAddress, last: dhcp.lastClientIPAddress };
      },
      { message: 'SetLANSettings carries the new start, and the range keeps its number of users' },
    )
    .toEqual({ first: newStart, last: withOctet(newStart, 3, octets(newStart)[3] + poolSize) });
  await settle(page);
  expect(writtenActions(mock), 'only the valid range is sent, in one SetLANSettings').toEqual(['router/SetLANSettings']);
});

test('after adding, editing and deleting a DHCP reservation, SetLANSettings carries exactly the reservations the page shows', async ({
  page,
  mock,
}) => {
  const recorded = recordedLan();
  if (recorded.dhcpSettings.reservations.length > 0) throw new Error('the recording holds a reservation; this spec starts from none');
  const added: Reservation = { macAddress: DOCUMENTATION_MAC, ipAddress: withOctet(recorded.ipAddress, 3, 60), description: 'e2e-printer' };
  const edited: Reservation = { ...added, ipAddress: withOctet(recorded.ipAddress, 3, 61), description: 'e2e-printer-2' };
  const editButton = pattern(`dhcp-reservation-edit-${reservationKey(added)}` as const);
  const row = pattern(`dhcp-reservation-item-${reservationKey(added)}` as const);
  const lastReservations = () => lanWrites(mock).at(-1)?.dhcpSettings.reservations;

  await openAndLogIn(page);
  await openLocalNetworkSettings(page);
  await openReservations(page);

  await clickById(page, 'dhcp-reservation-add');
  await fillReservation(page, added);
  await waitForId(page, editButton);
  await clickById(page, 'page-save');
  await expect.poll(lastReservations, { message: 'the first save carries the added reservation, the one the page lists' }).toEqual([added]);
  await settle(page);

  await pressById(page, editButton);
  await fillReservation(page, edited);
  await clickById(page, 'page-save');
  await expect.poll(lastReservations, { message: 'the second save carries the edited reservation' }).toEqual([edited]);
  await settle(page);

  await clickById(page, 'page-back');
  await openReservations(page);
  await expect(byId(page, editButton), 'the reopened page lists the reservation the router holds').toBeVisible();
  await expectTextOnPage(page, edited.description);

  await clickById(page, row);
  await expect(byId(page, row), 'the page shows the unticked reservation unchecked').toMatchAriaSnapshot('- checkbox [checked=false]');
  await clickById(page, 'page-save');
  await expect.poll(lastReservations, { message: 'the third save carries no reservation' }).toEqual([]);
  await settle(page);

  expect(writtenActions(mock), 'each save sends one SetLANSettings').toEqual([
    'router/SetLANSettings',
    'router/SetLANSettings',
    'router/SetLANSettings',
  ]);
});
