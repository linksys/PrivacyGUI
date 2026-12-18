import type { Page } from '@playwright/test';
import { findAction, openAndLogIn, openInternetSettings, writeCalls } from '../../harness/app';
import { test, expect } from '../../harness/app-test';
import { clickById, fillById, waitForId } from '../../harness/flutter';
import type { JnapCall, JnapMock } from '../../harness/jnap-mock';
import { part, pattern } from '../../harness/selectors';
import type { Id } from '../../harness/identifiers.generated';
import { BRIDGE_REDIRECTION, bridgeSaveAnswer, internetSettingsReads } from './internet-settings.answers';

const STATIC = {
  ipAddress: '192.0.2.10',
  subnetMask: '255.255.255.128',
  networkPrefixLength: 25,
  gateway: '192.0.2.1',
  dnsServer1: '198.51.100.53',
};
const PPPOE = { username: 'e2e-pppoe-user', password: 'e2e-pppoe-pass-1' };

interface WanSettingsRequest {
  wanType: string;
  staticSettings?: { ipAddress: string; networkPrefixLength: number; gateway: string; dnsServer1: string };
  pppoeSettings?: { username: string; password: string };
}

async function chooseConnectionType(page: Page, key: string): Promise<void> {
  await clickById(page, 'internet-ipv4-edit');
  await clickById(page, 'internet-connection-type');
  await clickById(page, part('internet-connection-type', `item-${key}`));
}

async function fillAddress(page: Page, field: Id, address: string): Promise<void> {
  const octets = address.split('.');
  for (const [index, octet] of octets.entries()) {
    await fillById(page, part(field, `octet-${index}`), octet);
  }
}

async function saveAndConfirm(page: Page): Promise<void> {
  await clickById(page, 'page-save');
  await clickById(page, 'internet-restart-confirm');
}

async function savedWanSettings(mock: JnapMock): Promise<WanSettingsRequest> {
  await expect.poll(() => writeCalls(mock).length, { message: 'the save is sent' }).toBeGreaterThan(0);
  const [save] = writeCalls(mock);
  const setWan = findAction(save.request as JnapCall[], 'router/SetWANSettings');
  expect(setWan, 'the save carries SetWANSettings').toBeDefined();
  return setWan!.request as WanSettingsRequest;
}

async function expectOneWriteOnceSettled(page: Page, mock: JnapMock): Promise<void> {
  await clickById(page, pattern('nav-home'));
  await waitForId(page, 'dashboard-devices');
  expect(writeCalls(mock), 'the save sends one write call').toHaveLength(1);
}

test.beforeEach(({ mock }) => {
  mock.seed(internetSettingsReads);
});

test('a Static connection is saved with the address, mask, gateway and DNS entered', async ({ page, mock }) => {
  await openAndLogIn(page);
  await openInternetSettings(page);
  await chooseConnectionType(page, 'static');
  await fillAddress(page, 'internet-ipv4-address', STATIC.ipAddress);
  await fillAddress(page, 'internet-subnet-mask', STATIC.subnetMask);
  await fillAddress(page, 'internet-default-gateway', STATIC.gateway);
  await fillAddress(page, 'internet-dns1', STATIC.dnsServer1);
  await saveAndConfirm(page);

  const wan = await savedWanSettings(mock);
  expect(wan.wanType, 'WAN type').toBe('Static');
  expect(wan.staticSettings?.ipAddress, 'IP address').toBe(STATIC.ipAddress);
  expect(wan.staticSettings?.networkPrefixLength, 'prefix length of the subnet mask').toBe(STATIC.networkPrefixLength);
  expect(wan.staticSettings?.gateway, 'default gateway').toBe(STATIC.gateway);
  expect(wan.staticSettings?.dnsServer1, 'DNS 1').toBe(STATIC.dnsServer1);

  await expectOneWriteOnceSettled(page, mock);
});

test('a PPPoE connection is saved with the user name and password entered', async ({ page, mock }) => {
  await openAndLogIn(page);
  await openInternetSettings(page);
  await chooseConnectionType(page, 'pppoe');
  await fillById(page, 'internet-username', PPPOE.username);
  await fillById(page, 'internet-password', PPPOE.password);
  await saveAndConfirm(page);

  const wan = await savedWanSettings(mock);
  expect(wan.wanType, 'WAN type').toBe('PPPoE');
  expect(wan.pppoeSettings?.username, 'PPPoE user name').toBe(PPPOE.username);
  expect(wan.pppoeSettings?.password, 'PPPoE password').toBe(PPPOE.password);

  await expectOneWriteOnceSettled(page, mock);
});

test('switching to Bridge goes to the address the router answers with, without following it', async ({ page, mock, appRoutes }) => {
  const redirection = `https://${BRIDGE_REDIRECTION.hostName}.${BRIDGE_REDIRECTION.domain}/`;
  mock.seed(bridgeSaveAnswer);
  appRoutes.expectNavigation(redirection);

  await openAndLogIn(page);
  await openInternetSettings(page);
  await chooseConnectionType(page, 'bridge');
  await saveAndConfirm(page);

  const wan = await savedWanSettings(mock);
  expect(wan.wanType, 'WAN type').toBe('Bridge');
  await expect
    .poll(() => appRoutes.navigations, { message: 'the app goes to the address in the answer of SetWANSettings' })
    .toEqual([redirection]);

  await expectOneWriteOnceSettled(page, mock);
});
