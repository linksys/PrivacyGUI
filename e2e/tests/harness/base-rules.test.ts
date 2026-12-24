import { test, expect } from '@playwright/test';
import { suiteBase } from '../../harness/base';
import { JnapMock, TRANSACTION_ACTION, actionBaseName, type JnapData } from '../../harness/jnap-mock';
import { defaultSetRules, defaultSideEffects } from '../../harness/set-rules';

type Output = Record<string, any>;

const JNAP = 'http://linksys.com/jnap/';
const ADMIN_PASSWORD = 'e2e-admin';
const AUTH = { 'X-JNAP-Authorization': `Basic ${Buffer.from(`admin:${ADMIN_PASSWORD}`).toString('base64')}` };

function baseAction(baseName: string): string {
  const action = Object.keys(suiteBase.data).find((candidate) => actionBaseName(candidate) === baseName);
  if (!action) throw new Error(`the base has no ${baseName}`);
  return action;
}

function baseOutput(baseName: string): Output {
  return structuredClone(suiteBase.data[baseAction(baseName)].output as Output);
}

function routerOn(data: JnapData = suiteBase.data): JnapMock {
  return new JnapMock({ data, setRules: defaultSetRules, sideEffects: defaultSideEffects, adminPassword: ADMIN_PASSWORD });
}

function read(mock: JnapMock, baseName: string): Output {
  return mock.handle(baseAction(baseName), {}, AUTH).output as Output;
}

function write(mock: JnapMock, action: string, request: unknown): void {
  const answer = mock.handle(`${JNAP}${action}`, request, AUTH);
  expect(answer.result, `${action} is answered OK`).toBe('OK');
  expect(answer.output, `${action} answers no output`).toEqual({});
  expect(mock.violations, `${action} raises no violation`).toEqual([]);
}

test('on the base, SetRadioSettings changes the name of the radio it is sent for, and no other', () => {
  const mock = routerOn();
  const [first, ...others] = baseOutput('wirelessap/GetRadioInfo').radios;

  write(mock, 'wirelessap/SetRadioSettings3', { radios: [{ radioID: first.radioID, settings: { ...first.settings, ssid: 'E2E Base Network' } }] });

  const radios = read(mock, 'wirelessap/GetRadioInfo').radios;
  expect(radios.find((r: Output) => r.radioID === first.radioID).settings.ssid).toBe('E2E Base Network');
  for (const other of others) {
    expect(radios.find((r: Output) => r.radioID === other.radioID).settings).toEqual(other.settings);
  }
});

test('on the base, SetGuestRadioSettings changes the guest network and its names', () => {
  const mock = routerOn();
  const guest = baseOutput('guestnetwork/GetGuestRadioSettings');

  write(mock, 'guestnetwork/SetGuestRadioSettings2', {
    isGuestNetworkEnabled: !guest.isGuestNetworkEnabled,
    radios: guest.radios.map((radio: Output) => ({ ...radio, guestSSID: 'E2E Base Guest' })),
  });

  const after = read(mock, 'guestnetwork/GetGuestRadioSettings');
  expect(after.isGuestNetworkEnabled).toBe(!guest.isGuestNetworkEnabled);
  expect(after.radios.map((radio: Output) => radio.guestSSID)).toEqual(guest.radios.map(() => 'E2E Base Guest'));
});

test('on the base, SetLANSettings changes the DHCP lease and keeps what only GetLANSettings reports', () => {
  const mock = routerOn();
  const lan = baseOutput('router/GetLANSettings');
  const dhcpSettings = { ...lan.dhcpSettings, leaseMinutes: 60 };

  write(mock, 'router/SetLANSettings', {
    ipAddress: lan.ipAddress,
    networkPrefixLength: lan.networkPrefixLength,
    hostName: lan.hostName,
    isDHCPEnabled: lan.isDHCPEnabled,
    dhcpSettings,
  });

  expect(read(mock, 'router/GetLANSettings')).toEqual({ ...lan, dhcpSettings });
});

test('on the base, SetDeviceMode changes the mode GetDeviceMode reports', () => {
  const mock = routerOn();
  expect(baseOutput('nodes/smartmode/GetDeviceMode').mode, 'the base router is a master').toBe('Master');

  write(mock, 'nodes/smartmode/SetDeviceMode', { mode: 'Slave' });

  expect(read(mock, 'nodes/smartmode/GetDeviceMode')).toEqual({ mode: 'Slave' });
});

test('on the base with auto configuration not acknowledged, SetUserAcknowledgedAutoConfiguration acknowledges it', () => {
  const action = baseAction('nodes/setup/GetAutoConfigurationSettings');
  const settings = baseOutput('nodes/setup/GetAutoConfigurationSettings');
  const mock = routerOn({ ...suiteBase.data, [action]: { result: 'OK', output: { ...settings, userAcknowledgedAutoConfiguration: false } } });

  write(mock, 'nodes/setup/SetUserAcknowledgedAutoConfiguration', {});

  expect(read(mock, 'nodes/setup/GetAutoConfigurationSettings')).toEqual({ ...settings, userAcknowledgedAutoConfiguration: true });
});

test('on the base, SetFirmwareUpdateSettings changes the update policy and keeps the window it is sent', () => {
  const mock = routerOn();
  const firmware = baseOutput('firmwareupdate/GetFirmwareUpdateSettings');
  expect(firmware.updatePolicy, 'the base installs updates by itself').toBe('AutomaticallyCheckAndInstall');

  write(mock, 'firmwareupdate/SetFirmwareUpdateSettings', { updatePolicy: 'AutomaticallyCheck', autoUpdateWindow: firmware.autoUpdateWindow });

  expect(read(mock, 'firmwareupdate/GetFirmwareUpdateSettings')).toEqual({ ...firmware, updatePolicy: 'AutomaticallyCheck' });
});

test('on the base, SetAdminPassword makes the new password the only one the router accepts', () => {
  const mock = routerOn();
  const check = baseAction('core/CheckAdminPassword');

  write(mock, 'core/SetAdminPassword3', { adminPassword: 'E2e-New-Admin-1' });

  expect(mock.handle(check, { adminPassword: 'E2e-New-Admin-1' }, {}).result).toBe('OK');
  expect(mock.handle(check, { adminPassword: ADMIN_PASSWORD }, {}).result).toBe('ErrorInvalidAdminPassword');
  expect(read(mock, 'core/IsAdminPasswordDefault')).toEqual({ isAdminPasswordDefault: false });
});

test('on the base, SetWANSettings to Static replaces the DHCP connection and keeps the VLAN limits', () => {
  const mock = routerOn();
  const wan = baseOutput('router/GetWANSettings');
  const staticSettings = { ipAddress: '10.92.12.50', networkPrefixLength: 24, gateway: '10.92.12.1', dnsServer1: '203.0.113.1' };

  write(mock, 'router/SetWANSettings5', { wanType: 'Static', staticSettings, mtu: 0, wanTaggingSettings: { isEnabled: false } });

  expect(read(mock, 'router/GetWANSettings')).toEqual({
    wanType: 'Static',
    staticSettings,
    mtu: 0,
    wanTaggingSettings: { isEnabled: false, vlanLowerLimit: wan.wanTaggingSettings.vlanLowerLimit, vlanUpperLimit: wan.wanTaggingSettings.vlanUpperLimit },
  });
});

test('on the base, SetWANSettings to Bridge answers the redirection to the host name of the router, in the local domain', () => {
  const mock = routerOn();
  const { hostName } = baseOutput('router/GetLANSettings');

  const answer = mock.handle(`${JNAP}router/SetWANSettings5`, { wanType: 'Bridge', bridgeSettings: { useStaticSettings: false }, mtu: 0 }, AUTH);

  expect(answer).toEqual({ result: 'OK', output: { redirection: { hostName, domain: 'local' } } });
  expect(mock.violations).toEqual([]);
  expect(read(mock, 'router/GetWANSettings').wanType).toBe('Bridge');
});

test('on the base, SetIPv6Settings changes the IPv6 WAN type and keeps the DUID', () => {
  const mock = routerOn();
  const ipv6 = baseOutput('router/GetIPv6Settings');

  write(mock, 'router/SetIPv6Settings2', { wanType: 'Pass-through' });

  expect(read(mock, 'router/GetIPv6Settings')).toEqual({ wanType: 'Pass-through', duid: ipv6.duid });
});

test('on the base, SetMACAddressCloneSettings turns MAC address cloning on with the address it is sent', () => {
  const mock = routerOn();
  expect(baseOutput('router/GetMACAddressCloneSettings'), 'the base clones no MAC address').toEqual({ isMACAddressCloneEnabled: false });

  write(mock, 'router/SetMACAddressCloneSettings', { isMACAddressCloneEnabled: true, macAddress: '02:E2:E0:00:00:31' });

  expect(read(mock, 'router/GetMACAddressCloneSettings')).toEqual({ isMACAddressCloneEnabled: true, macAddress: '02:E2:E0:00:00:31' });
});

test('on the base, SetDDNSSettings turns DDNS on with the provider and the settings it is sent', () => {
  const mock = routerOn();
  expect(baseOutput('ddns/GetDDNSSettings'), 'DDNS is off in the base').toEqual({ ddnsProvider: 'None' });
  const dynDNSSettings = { username: 'e2e-ddns-user', password: 'e2e-ddns-pass-1', hostName: 'e2e-home.dyndns.org', isWildcardEnabled: false, mode: 'Dynamic', isMailExchangeEnabled: false };

  write(mock, 'ddns/SetDDNSSettings', { ddnsProvider: 'DynDNS', dynDNSSettings });

  expect(read(mock, 'ddns/GetDDNSSettings')).toEqual({ ddnsProvider: 'DynDNS', dynDNSSettings });
});

for (const [readAction, writeAction] of [
  ['firewall/GetSinglePortForwardingRules', 'firewall/SetSinglePortForwardingRules'],
  ['firewall/GetPortRangeForwardingRules', 'firewall/SetPortRangeForwardingRules'],
  ['firewall/GetPortRangeTriggeringRules', 'firewall/SetPortRangeTriggeringRules'],
]) {
  test(`on the base, ${writeAction.split('/')[1]} replaces the rules and keeps the limits ${readAction.split('/')[1]} reports`, () => {
    const mock = routerOn();
    const before = baseOutput(readAction);
    expect(before.rules.length, 'the base holds a rule').toBeGreaterThan(0);

    write(mock, writeAction, { rules: [] });

    expect(read(mock, readAction)).toEqual({ ...before, rules: [] });
  });
}

test('on the base, RefreshNodesWirelessNetworkConnections is answered and changes nothing, since only a later read shows a new measurement', () => {
  const mock = routerOn();

  write(mock, 'nodes/networkconnections/RefreshNodesWirelessNetworkConnections', {});

  expect(read(mock, 'nodes/networkconnections/GetNodesWirelessNetworkConnections')).toEqual(
    baseOutput('nodes/networkconnections/GetNodesWirelessNetworkConnections'),
  );
});

test('on the base, a Wi-Fi save answers WirelessInterruption, as the bench records show', () => {
  const mock = routerOn();
  const radios = baseOutput('wirelessap/GetRadioInfo').radios;
  const guest = baseOutput('guestnetwork/GetGuestRadioSettings');

  const answer = mock.handle(
    TRANSACTION_ACTION,
    [
      { action: `${JNAP}wirelessap/SetRadioSettings3`, request: { radios: radios.map((r: Output) => ({ radioID: r.radioID, settings: r.settings })) } },
      { action: `${JNAP}guestnetwork/SetGuestRadioSettings2`, request: { isGuestNetworkEnabled: guest.isGuestNetworkEnabled, radios: guest.radios } },
    ],
    AUTH,
  );

  expect(answer.result).toBe('OK');
  expect(answer.sideEffects).toEqual(['WirelessInterruption']);
  expect(mock.violations).toEqual([]);
});

test('on the base, SetLANSettings answers WiredInterruption and WirelessInterruption, as every LAN save on the bench did', () => {
  const mock = routerOn();
  const lan = baseOutput('router/GetLANSettings');

  const answer = mock.handle(
    `${JNAP}router/SetLANSettings`,
    { ...pickLan(lan), dhcpSettings: { ...lan.dhcpSettings, leaseMinutes: 60 } },
    AUTH,
  );

  expect(answer.sideEffects).toEqual(['WiredInterruption', 'WirelessInterruption']);
  expect(mock.unreachable, 'the router stays at its address').toBe(false);
});

test('on the base, a SetLANSettings that changes the reservations answers DHCPRestart too, as the bench did', () => {
  const mock = routerOn();
  const lan = baseOutput('router/GetLANSettings');
  const reservations = [{ macAddress: '00:00:5E:00:53:01', ipAddress: '192.168.1.60', description: 'e2e-printer' }];

  const answer = mock.handle(`${JNAP}router/SetLANSettings`, { ...pickLan(lan), dhcpSettings: { ...lan.dhcpSettings, reservations } }, AUTH);

  expect(answer.sideEffects).toEqual(['DHCPRestart', 'WiredInterruption', 'WirelessInterruption']);
});

test('on the base, a SetLANSettings that changes the LAN IP is answered, and then the router no longer answers at its old address', () => {
  const mock = routerOn();
  const lan = baseOutput('router/GetLANSettings');

  write(mock, 'router/SetLANSettings', { ...pickLan(lan), ipAddress: '192.168.1.2' });

  expect(mock.unreachable, 'the router moved to its new address').toBe(true);
  mock.reset();
  expect(mock.unreachable, 'reset() brings it back').toBe(false);
});

function pickLan(lan: Output): Output {
  const { ipAddress, networkPrefixLength, hostName, isDHCPEnabled, dhcpSettings } = lan;
  return { ipAddress, networkPrefixLength, hostName, isDHCPEnabled, dhcpSettings };
}
