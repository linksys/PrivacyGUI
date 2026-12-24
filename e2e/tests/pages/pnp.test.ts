import { baseNames, expectTextOnPage, finishPnp, keepPnpWifiDefaults, logInToPnp, openApp, writeCalls } from '../../harness/app';
import { baseAnswer, baseOutput, test, expect } from '../../harness/app-test';
import { clickById, fillById, waitForId } from '../../harness/flutter';
import { TRANSACTION_ACTION, type JnapCall, type JnapMock } from '../../harness/jnap-mock';

interface Radio {
  settings: { ssid: string };
}

async function firstSave(mock: JnapMock): Promise<string[]> {
  await expect.poll(() => writeCalls(mock).length, { message: 'the save is sent' }).toBeGreaterThan(0);
  const [save] = writeCalls(mock);
  expect(save.action, 'the save is a transaction').toBe(TRANSACTION_ACTION);
  return baseNames(save.request as JnapCall[]);
}

test.describe('on a configured router that has not acknowledged auto configuration', () => {
  test.use({ scenarios: ['pnp'] });

  test('PnP saves the firmware policy and the acknowledgement on its default path, and ends on the Dashboard, which shows the Wi-Fi of the base', async ({
    page,
    mock,
  }) => {
    const ssid = (baseOutput('wirelessap/GetRadioInfo').radios as Radio[])[0].settings.ssid;

    await openApp(page);
    await logInToPnp(page);
    await keepPnpWifiDefaults(page);

    expect(await firstSave(mock), 'the save writes the guest network, the firmware policy and the acknowledgement').toEqual([
      'guestnetwork/SetGuestRadioSettings',
      'firmwareupdate/SetFirmwareUpdateSettings',
      'nodes/setup/SetUserAcknowledgedAutoConfiguration',
    ]);
    await finishPnp(page);
    await expectTextOnPage(page, ssid);
  });
});

test.describe('on a router back from a factory reset', () => {
  test.use({ scenarios: ['factoryReset'] });

  test('PnP offers to continue without a password, and its save sets the router to Master and the admin password, and ends on the Dashboard, which shows the Wi-Fi of the base', async ({
    page,
    mock,
  }) => {
    const ssid = (baseOutput('wirelessap/GetRadioInfo').radios as Radio[])[0].settings.ssid;

    await openApp(page);
    await clickById(page, 'pnp-admin-continue');
    await keepPnpWifiDefaults(page);

    expect(await firstSave(mock), 'the save sets the device mode and the admin password').toEqual([
      'guestnetwork/SetGuestRadioSettings',
      'firmwareupdate/SetFirmwareUpdateSettings',
      'nodes/smartmode/SetDeviceMode',
      'core/SetAdminPassword',
    ]);
    await finishPnp(page);
    await expectTextOnPage(page, ssid);
  });
});

test.describe('on a router whose WAN port has no connection', () => {
  test.use({ scenarios: ['pnp', 'noWanConnection'] });

  test('PnP opens its ISP troubleshooter, and a PPPoE save is answered and PnP goes on to its first step', async ({ page, mock }) => {
    const wanStatus = baseAnswer('router/GetWANStatus');
    const internet = baseAnswer('nodes/setup/GetInternetConnectionStatus');

    await openApp(page);
    await logInToPnp(page);
    await clickById(page, 'pnp-no-internet-enter-isp');
    await clickById(page, 'pnp-isp-pppoe');
    await fillById(page, 'pnp-pppoe-username', 'e2e-pppoe-user');
    await fillById(page, 'pnp-pppoe-password', 'e2e-pppoe-pass-1');
    await clickById(page, 'pnp-pppoe-next');

    expect(await firstSave(mock), 'the WAN save holds SetWANSettings only').toEqual(['router/SetWANSettings']);
    // The ISP connects on PPPoE: the base's connection as PPPoE, without the DHCP-only lease, with the state the
    // JNAP reference gives only for PPPoE (WANConnectionInfo), and the base's internet status.
    const { dhcpLeaseMinutes: _, ...connection } = wanStatus.answer.output.wanConnection as Record<string, unknown>;
    mock.seed({
      [wanStatus.action]: {
        result: 'OK',
        output: { ...wanStatus.answer.output, detectedWANType: 'PPPoE', state: 'Connected', wanConnection: { ...connection, wanType: 'PPPoE' } },
      },
      [internet.action]: internet.answer,
    });

    await waitForId(page, 'pnp-wifi-ssid-all', 90_000);
  });
});
