import { expect } from '@playwright/test';
import { baseData, test } from '../../harness/app-test';
import { actionBaseName, type JnapData } from '../../harness/jnap-mock';
import { applyScenarios, scenarios, type ScenarioName } from '../../harness/scenarios';

type Output = Record<string, any>;

function outputOf(data: JnapData, baseName: string): Output {
  const entry = Object.entries(data).find(([action]) => actionBaseName(action) === baseName);
  if (!entry) throw new Error(`no ${baseName}`);
  return entry[1].output as Output;
}

function changedActions(data: JnapData): string[] {
  return Object.keys(data)
    .filter((action) => JSON.stringify(data[action]) !== JSON.stringify(baseData[action]))
    .map(actionBaseName)
    .sort();
}

test('every scenario applies to the base, names its source and changes only answers the base holds', () => {
  for (const name of Object.keys(scenarios) as ScenarioName[]) {
    const { data } = applyScenarios(baseData, [name]);
    expect(scenarios[name].source.trim(), `${name} names its source`).toBeTruthy();
    expect(Object.keys(data).sort(), `${name} adds no action`).toEqual(Object.keys(baseData).sort());
    expect(changedActions(data).length, `${name} changes the base`).toBeGreaterThan(0);
  }
});

test('pnp changes the three values that send boot to PnP, and nothing else', () => {
  const { data, adminPassword } = applyScenarios(baseData, ['pnp']);

  expect(changedActions(data)).toEqual(['core/IsAdminPasswordDefault', 'nodes/setup/GetAutoConfigurationSettings', 'nodes/setup/IsAdminPasswordSetByUser']);
  expect(outputOf(data, 'nodes/setup/GetAutoConfigurationSettings').userAcknowledgedAutoConfiguration).toBe(false);
  expect(outputOf(data, 'core/IsAdminPasswordDefault').isAdminPasswordDefault).toBe(true);
  expect(outputOf(data, 'nodes/setup/IsAdminPasswordSetByUser').isAdminPasswordSetByUser).toBe(false);
  expect(adminPassword, 'pnp keeps the admin password').toBeUndefined();
});

test('factoryReset is PnP on an unconfigured router whose admin password is the default', () => {
  const { data, adminPassword } = applyScenarios(baseData, ['factoryReset']);

  expect(outputOf(data, 'nodes/setup/GetAutoConfigurationSettings').userAcknowledgedAutoConfiguration).toBe(false);
  expect(outputOf(data, 'nodes/smartmode/GetDeviceMode').mode).toBe('Unconfigured');
  expect(adminPassword).toBe('admin');
});

test('autoMasterDone after pnp is a master that Auto Master set up, with the Wi-Fi password as its admin password', () => {
  const { data, adminPassword } = applyScenarios(baseData, ['pnp', 'autoMasterDone']);
  const radios = outputOf(baseData, 'wirelessap/GetRadioInfo').radios as Output[];
  const primary = radios.find((radio) => radio.band.includes('2.4')) ?? radios[0];

  expect(outputOf(data, 'nodes/setup/GetAutoMasterStatus').autoMasterStatus).toBe('Complete');
  expect(outputOf(data, 'nodes/smartmode/GetDeviceMode').mode).toBe('Master');
  expect(outputOf(data, 'core/IsAdminPasswordDefault').isAdminPasswordDefault, 'the later scenario wins').toBe(false);
  expect(adminPassword).toBe(primary.settings.wpaPersonalSettings.passphrase);
});

test('noWanConnection leaves the WAN port without a connection', () => {
  const { data } = applyScenarios(baseData, ['noWanConnection']);
  const wan = outputOf(data, 'router/GetWANStatus');

  expect(outputOf(data, 'nodes/setup/GetInternetConnectionStatus').connectionStatus).toBe('NoWANConnection');
  expect(wan.wanStatus).toBe('Connecting');
  expect(wan.wanConnection).toBeUndefined();
});

test('guestWifiOn turns the guest network on, and customDnsAndWins sets three DNS servers and a WINS server', () => {
  expect(outputOf(applyScenarios(baseData, ['guestWifiOn']).data, 'guestnetwork/GetGuestRadioSettings').isGuestNetworkEnabled).toBe(true);

  const dhcp = outputOf(applyScenarios(baseData, ['customDnsAndWins']).data, 'router/GetLANSettings').dhcpSettings;
  expect([dhcp.dnsServer1, dhcp.dnsServer2, dhcp.dnsServer3, dhcp.winsServer]).toEqual(['8.8.8.8', '8.8.4.4', '1.1.1.1', '192.168.1.5']);
});

test('a scenario that changes an answer the data does not hold fails, naming it', () => {
  expect(() => applyScenarios({}, ['guestWifiOn'])).toThrow('the scenario guestWifiOn changes guestnetwork/GetGuestRadioSettings, which the data does not hold');
});

test.describe('a test that names scenarios', () => {
  test.use({ scenarios: ['pnp', 'factoryReset'] });

  test('starts the mock on them, with their admin password, and reset() returns to them', ({ mock }) => {
    const getMode = Object.keys(baseData).find((action) => actionBaseName(action) === 'nodes/smartmode/GetDeviceMode')!;
    const check = Object.keys(baseData).find((action) => actionBaseName(action) === 'core/CheckAdminPassword')!;

    expect(mock.handle(getMode, {}, {}).output).toEqual({ mode: 'Unconfigured' });
    expect(mock.handle(check, { adminPassword: 'admin' }, {}).result).toBe('OK');

    mock.reset();
    expect(mock.handle(getMode, {}, {}).output, 'reset() returns to the scenario, not to the base').toEqual({ mode: 'Unconfigured' });
  });
});
