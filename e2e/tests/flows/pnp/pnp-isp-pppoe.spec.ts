import { baseNames, logInToPnp, openApp, requestOf, writeCalls } from '../../../harness/app';
import { test, expect } from '../../../harness/app-test';
import { clickById, fillById } from '../../../harness/flutter';
import { TRANSACTION_ACTION, type JnapCall } from '../../../harness/jnap-mock';
import { byId } from '../../../harness/selectors';
import { bootToPnpValues, ispSettingsReads, noWanConnection, pnpReads, pppoeConnected } from './pnp-seeds';

const PPPOE_USERNAME = 'e2e-pppoe-user';
const PPPOE_PASSWORD = 'e2e-pppoe-pass-1';

interface WanSettingsRequest {
  wanType: string;
  pppoeSettings?: { username: string; password: string };
  wanTaggingSettings: { isEnabled: boolean };
}

test('through the ISP troubleshooter, PPPoE is saved once and PnP goes on to its first step', async ({ page, mock }) => {
  mock.seed({ ...bootToPnpValues(), ...pnpReads(), ...ispSettingsReads(), ...noWanConnection() });

  await openApp(page);
  await logInToPnp(page);
  await clickById(page, 'pnp-no-internet-enter-isp');
  await clickById(page, 'pnp-isp-pppoe');
  await fillById(page, 'pnp-pppoe-username', PPPOE_USERNAME);
  await fillById(page, 'pnp-pppoe-password', PPPOE_PASSWORD);
  await clickById(page, 'pnp-pppoe-next');

  await expect.poll(() => writeCalls(mock).length, { message: 'the PPPoE settings are sent' }).toBeGreaterThan(0);
  mock.seed(pppoeConnected());
  const [save] = writeCalls(mock);
  expect(save.action, 'the WAN save is a transaction').toBe(TRANSACTION_ACTION);
  const transaction = save.request as JnapCall[];
  expect(baseNames(transaction), 'the WAN save holds SetWANSettings only').toEqual(['router/SetWANSettings']);
  const wan = requestOf(transaction, 'router/SetWANSettings') as unknown as WanSettingsRequest;
  expect(wan.wanType, 'WAN type').toBe('PPPoE');
  expect(wan.pppoeSettings?.username, 'PPPoE user name').toBe(PPPOE_USERNAME);
  expect(wan.pppoeSettings?.password, 'PPPoE password').toBe(PPPOE_PASSWORD);
  expect(wan.wanTaggingSettings.isEnabled, 'no VLAN').toBe(false);

  await expect(byId(page, 'pnp-wifi-ssid-all').first(), 'PnP goes on to its first step').toBeVisible({ timeout: 90_000 });

  expect(writeCalls(mock), 'the PPPoE settings are sent once, and nothing else is written').toHaveLength(1);
});
