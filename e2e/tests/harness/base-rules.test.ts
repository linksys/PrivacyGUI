import { test, expect } from '@playwright/test';
import { suiteBase } from '../../harness/base';
import { JnapMock, actionBaseName, type JnapData } from '../../harness/jnap-mock';
import { defaultSetRules } from '../../harness/set-rules';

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
  return new JnapMock({ data, setRules: defaultSetRules, adminPassword: ADMIN_PASSWORD });
}

function read(mock: JnapMock, baseName: string): Output {
  return mock.handle(baseAction(baseName), {}, AUTH).output as Output;
}

function write(mock: JnapMock, action: string, request: unknown): void {
  expect(mock.handle(`${JNAP}${action}`, request, AUTH), `${action} is answered OK`).toEqual({ result: 'OK', output: {} });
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
