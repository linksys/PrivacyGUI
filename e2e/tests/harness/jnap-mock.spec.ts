import { test, expect } from '@playwright/test';
import { JnapMock } from '../../harness/jnap-mock';
import { defaultSetRules } from '../../harness/set-rules';

const GET_DEVICE_INFO = 'http://linksys.com/jnap/core/GetDeviceInfo';
const TRANSACTION = 'http://linksys.com/jnap/core/Transaction';
const basic = (password: string) => `Basic ${Buffer.from(`admin:${password}`).toString('base64')}`;
const AUTH = { 'X-JNAP-Authorization': basic('e2e-admin') };

test('a recorded action answers with its recorded output', () => {
  const mock = new JnapMock({
    data: { [GET_DEVICE_INFO]: { result: 'OK', output: { modelNumber: 'M63TS-EU' } } },
    adminPassword: 'e2e-admin',
  });

  expect(mock.handle(GET_DEVICE_INFO, {}, {})).toEqual({
    result: 'OK',
    output: { modelNumber: 'M63TS-EU' },
  });
});

test('a transaction answers each of its actions in order', () => {
  const getRadioInfo = 'http://linksys.com/jnap/wirelessap/GetRadioInfo3';
  const mock = new JnapMock({
    data: {
      [GET_DEVICE_INFO]: { result: 'OK', output: { modelNumber: 'M63TS-EU' } },
      [getRadioInfo]: { result: 'OK', output: { radios: [] } },
    },
    adminPassword: 'e2e-admin',
  });

  const response = mock.handle(
    TRANSACTION,
    [
      { action: getRadioInfo, request: {} },
      { action: GET_DEVICE_INFO, request: {} },
    ],
    AUTH,
  );

  expect(response).toEqual({
    result: 'OK',
    responses: [
      { result: 'OK', output: { radios: [] } },
      { result: 'OK', output: { modelNumber: 'M63TS-EU' } },
    ],
  });
});

test('a transaction holding an unknown action fails and names that action', () => {
  const mock = new JnapMock({
    data: { [GET_DEVICE_INFO]: { result: 'OK', output: {} } },
    adminPassword: 'e2e-admin',
  });

  const response = mock.handle(
    TRANSACTION,
    [
      { action: GET_DEVICE_INFO, request: {} },
      { action: 'http://linksys.com/jnap/core/GetUnknownThing', request: {} },
    ],
    {},
  );

  expect(response.result).toBe('_ErrorUnknownAction');
  expect(mock.violations).toEqual([
    'JNAP mock has no data or rule for http://linksys.com/jnap/core/GetUnknownThing',
  ]);
});

test('the request log keeps every call the app sent, transactions whole', () => {
  const mock = new JnapMock({
    data: { [GET_DEVICE_INFO]: { result: 'OK', output: {} } },
    adminPassword: 'e2e-admin',
  });

  mock.handle(GET_DEVICE_INFO, {}, {});
  mock.handle(TRANSACTION, [{ action: GET_DEVICE_INFO, request: { a: 1 } }], {});

  expect(mock.calls).toEqual([
    { action: GET_DEVICE_INFO, request: {} },
    { action: TRANSACTION, request: [{ action: GET_DEVICE_INFO, request: { a: 1 } }] },
  ]);
});

test('SetRadioSettings changes what GetRadioInfo returns for that radio only, whatever the version', () => {
  const getRadioInfo = 'http://linksys.com/jnap/wirelessap/GetRadioInfo3';
  const mock = new JnapMock({
    data: {
      [getRadioInfo]: {
        result: 'OK',
        output: {
          isBandSteeringSupported: true,
          radios: [
            { radioID: 'RADIO_2.4GHz', band: '2.4GHz', settings: { ssid: 'Old-24', security: 'WPA2-Personal' } },
            { radioID: 'RADIO_5GHz', band: '5GHz', settings: { ssid: 'Old-5', security: 'WPA2-Personal' } },
          ],
        },
      },
    },
    setRules: defaultSetRules,
    adminPassword: 'e2e-admin',
  });

  const setResponse = mock.handle(
    'http://linksys.com/jnap/wirelessap/SetRadioSettings2',
    { radios: [{ radioID: 'RADIO_5GHz', settings: { ssid: 'New-5', security: 'WPA3-Personal' } }] },
    AUTH,
  );

  expect(setResponse).toEqual({ result: 'OK', output: {} });
  expect(mock.handle(getRadioInfo, {}, AUTH).output).toEqual({
    isBandSteeringSupported: true,
    radios: [
      { radioID: 'RADIO_2.4GHz', band: '2.4GHz', settings: { ssid: 'Old-24', security: 'WPA2-Personal' } },
      { radioID: 'RADIO_5GHz', band: '5GHz', settings: { ssid: 'New-5', security: 'WPA3-Personal' } },
    ],
  });
  expect(mock.violations).toEqual([]);
});

test('SetGuestRadioSettings changes what GetGuestRadioSettings returns', () => {
  const getGuest = 'http://linksys.com/jnap/guestnetwork/GetGuestRadioSettings2';
  const mock = new JnapMock({
    data: {
      [getGuest]: {
        result: 'OK',
        output: {
          isGuestNetworkACaptivePortal: false,
          isGuestNetworkEnabled: false,
          maxSimultaneousGuests: 50,
          radios: [
            { radioID: 'RADIO_2.4GHz', isEnabled: true, broadcastGuestSSID: true, guestSSID: 'Old-Guest', guestWPAPassphrase: 'old-pass', canEnableRadio: true },
          ],
        },
      },
    },
    setRules: defaultSetRules,
    adminPassword: 'e2e-admin',
  });

  mock.handle(
    'http://linksys.com/jnap/guestnetwork/SetGuestRadioSettings2',
    {
      isGuestNetworkEnabled: true,
      radios: [
        { radioID: 'RADIO_2.4GHz', isEnabled: true, broadcastGuestSSID: true, guestSSID: 'New-Guest', guestWPAPassphrase: 'new-pass', canEnableRadio: true },
      ],
    },
    AUTH,
  );

  expect(mock.handle(getGuest, {}, AUTH).output).toEqual({
    isGuestNetworkACaptivePortal: false,
    isGuestNetworkEnabled: true,
    maxSimultaneousGuests: 50,
    radios: [
      { radioID: 'RADIO_2.4GHz', isEnabled: true, broadcastGuestSSID: true, guestSSID: 'New-Guest', guestWPAPassphrase: 'new-pass', canEnableRadio: true },
    ],
  });
});

test('SetLANSettings changes what GetLANSettings returns, and its DHCP settings replace the old ones whole', () => {
  const getLan = 'http://linksys.com/jnap/router/GetLANSettings';
  const mock = new JnapMock({
    data: {
      [getLan]: {
        result: 'OK',
        output: {
          ipAddress: '192.168.1.1',
          networkPrefixLength: 24,
          minNetworkPrefixLength: 16,
          maxNetworkPrefixLength: 30,
          hostName: 'old-host',
          minAllowedDHCPLeaseMinutes: 2,
          maxAllowedDHCPLeaseMinutes: 525600,
          maxDHCPReservationDescriptionLength: 63,
          isDHCPEnabled: true,
          dhcpSettings: {
            leaseMinutes: 720,
            firstClientIPAddress: '192.168.1.100',
            lastClientIPAddress: '192.168.1.249',
            dnsServer1: '192.168.1.53',
            reservations: [],
          },
        },
      },
    },
    setRules: defaultSetRules,
    adminPassword: 'e2e-admin',
  });
  const dhcpSettings = {
    leaseMinutes: 60,
    firstClientIPAddress: '192.168.1.50',
    lastClientIPAddress: '192.168.1.99',
    reservations: [{ macAddress: '00:00:5E:00:53:01', ipAddress: '192.168.1.60', description: 'printer' }],
  };

  const setResponse = mock.handle(
    'http://linksys.com/jnap/router/SetLANSettings',
    { ipAddress: '192.168.1.2', networkPrefixLength: 24, hostName: 'new-host', isDHCPEnabled: true, dhcpSettings },
    AUTH,
  );

  expect(setResponse).toEqual({ result: 'OK', output: {} });
  expect(mock.handle(getLan, {}, AUTH).output).toEqual({
    ipAddress: '192.168.1.2',
    networkPrefixLength: 24,
    minNetworkPrefixLength: 16,
    maxNetworkPrefixLength: 30,
    hostName: 'new-host',
    minAllowedDHCPLeaseMinutes: 2,
    maxAllowedDHCPLeaseMinutes: 525600,
    maxDHCPReservationDescriptionLength: 63,
    isDHCPEnabled: true,
    dhcpSettings,
  });
  expect(mock.violations).toEqual([]);
});

test('SetLANSettings without DHCP settings is a violation, and changes nothing', () => {
  const getLan = 'http://linksys.com/jnap/router/GetLANSettings';
  const setLan = 'http://linksys.com/jnap/router/SetLANSettings';
  const recorded = {
    ipAddress: '192.168.1.1',
    networkPrefixLength: 24,
    hostName: 'old-host',
    isDHCPEnabled: true,
    dhcpSettings: { leaseMinutes: 720, firstClientIPAddress: '192.168.1.100', lastClientIPAddress: '192.168.1.249', reservations: [] },
  };
  const mock = new JnapMock({ data: { [getLan]: { result: 'OK', output: recorded } }, setRules: defaultSetRules, adminPassword: 'e2e-admin' });

  mock.handle(setLan, { ipAddress: '192.168.1.2', networkPrefixLength: 24, hostName: 'old-host', isDHCPEnabled: false }, AUTH);

  expect(mock.violations).toEqual([`JNAP mock has no rule for ${setLan} without dhcpSettings`]);
  expect(mock.handle(getLan, {}, AUTH).output).toEqual(recorded);
});

test('SetLANSettings without any of its other required inputs is a violation that names them', () => {
  const getLan = 'http://linksys.com/jnap/router/GetLANSettings';
  const setLan = 'http://linksys.com/jnap/router/SetLANSettings';
  const recorded = { ipAddress: '192.168.1.1', networkPrefixLength: 24, hostName: 'old-host', isDHCPEnabled: true, dhcpSettings: {} };
  const mock = new JnapMock({ data: { [getLan]: { result: 'OK', output: recorded } }, setRules: defaultSetRules, adminPassword: 'e2e-admin' });

  mock.handle(setLan, { networkPrefixLength: 24, isDHCPEnabled: true, dhcpSettings: {} }, AUTH);

  expect(mock.violations).toEqual([`JNAP mock has no rule for ${setLan} without ipAddress, hostName`]);
  expect(mock.handle(getLan, {}, AUTH).output).toEqual(recorded);
});

test('a firmware check is answered, and an install is a violation', () => {
  const mock = new JnapMock({ data: {}, setRules: defaultSetRules, adminPassword: 'e2e-admin' });
  const updateNow = 'http://linksys.com/jnap/nodes/firmwareupdate/UpdateFirmwareNow';

  expect(mock.handle(updateNow, { onlyCheck: true }, AUTH)).toEqual({ result: 'OK', output: {} });
  expect(mock.violations).toEqual([]);

  mock.handle(updateNow, { onlyCheck: false }, AUTH);
  expect(mock.violations).toEqual([`JNAP mock has no rule for ${updateNow} without onlyCheck`]);
});

test('an action that needs the admin password answers only to the right one', () => {
  const getRadioInfo = 'http://linksys.com/jnap/wirelessap/GetRadioInfo3';
  const mock = new JnapMock({ data: { [getRadioInfo]: { result: 'OK', output: { radios: [] } } }, adminPassword: 'e2e-admin' });

  expect(mock.handle(getRadioInfo, {}, {}).result).toBe('_ErrorUnauthorized');
  expect(mock.handle(getRadioInfo, {}, { 'x-jnap-authorization': basic('wrong') }).result).toBe('_ErrorUnauthorized');
  expect(mock.handle(getRadioInfo, {}, AUTH).result).toBe('OK');
  expect(mock.violations).toEqual([]);
});

test('an action the firmware marks noauth answers whatever the header, alone or in a transaction', () => {
  const isDefault = 'http://linksys.com/jnap/core/IsAdminPasswordDefault';
  const isSetByUser = 'http://linksys.com/jnap/nodes/setup/IsAdminPasswordSetByUser';
  const mock = new JnapMock({
    data: {
      [GET_DEVICE_INFO]: { result: 'OK', output: { modelNumber: 'M63TS-EU' } },
      [isDefault]: { result: 'OK', output: { isAdminPasswordDefault: false } },
      [isSetByUser]: { result: 'OK', output: { isAdminPasswordSetByUser: true } },
    },
    adminPassword: 'e2e-admin',
  });

  expect(mock.handle(GET_DEVICE_INFO, {}, {}).result).toBe('OK');
  expect(mock.handle(GET_DEVICE_INFO, {}, { 'X-JNAP-Authorization': basic('wrong') }).result).toBe('OK');
  const boot = mock.handle(TRANSACTION, [{ action: isDefault, request: {} }, { action: isSetByUser, request: {} }], {
    'X-JNAP-Authorization': basic('admin'),
  });
  expect(boot.result).toBe('OK');
});

test('a transaction holding an action that needs the password is unauthorized without it', () => {
  const getRadioInfo = 'http://linksys.com/jnap/wirelessap/GetRadioInfo3';
  const mock = new JnapMock({
    data: {
      [GET_DEVICE_INFO]: { result: 'OK', output: {} },
      [getRadioInfo]: { result: 'OK', output: { radios: [] } },
    },
    adminPassword: 'e2e-admin',
  });

  const items = [{ action: GET_DEVICE_INFO, request: {} }, { action: getRadioInfo, request: {} }];
  expect(mock.handle(TRANSACTION, items, { 'X-JNAP-Authorization': basic('admin') }).result).toBe('_ErrorUnauthorized');
  expect(mock.handle(TRANSACTION, items, AUTH).result).toBe('OK');
});

test('CheckAdminPassword answers by the password in its body', () => {
  const check = 'http://linksys.com/jnap/core/CheckAdminPassword3';
  const mock = new JnapMock({ data: {}, adminPassword: 'e2e-admin' });

  expect(mock.handle(check, { adminPassword: 'e2e-admin' }, AUTH)).toEqual({ result: 'OK', output: { isPasswordValid: true } });
  expect(mock.handle(check, { adminPassword: 'wrong' }, {})).toEqual({
    result: 'ErrorInvalidAdminPassword',
    output: { attemptsRemaining: 4, delayTimeRemaining: 5 },
  });
  expect(mock.violations).toEqual([]);
});

test('seed replaces an action\'s answer, and reset returns to the recorded data', () => {
  const mock = new JnapMock({
    data: { [GET_DEVICE_INFO]: { result: 'OK', output: { modelNumber: 'M63TS-EU' } } },
    adminPassword: 'e2e-admin',
  });

  mock.seed({ [GET_DEVICE_INFO]: { result: 'ErrorUnexpected' } });
  expect(mock.handle(GET_DEVICE_INFO, {}, {})).toEqual({ result: 'ErrorUnexpected' });

  mock.handle('http://linksys.com/jnap/core/GetUnknownThing', {}, {});
  mock.reset();

  expect(mock.calls).toEqual([]);
  expect(mock.violations).toEqual([]);
  expect(mock.handle(GET_DEVICE_INFO, {}, {})).toEqual({ result: 'OK', output: { modelNumber: 'M63TS-EU' } });
});

test('an action with no data or rule is a violation that names the action', () => {
  const mock = new JnapMock({ data: {}, adminPassword: 'e2e-admin' });

  const response = mock.handle('http://linksys.com/jnap/router/GetWANStatus3', {}, {});

  expect(response.result).toBe('_ErrorUnknownAction');
  expect(mock.violations).toEqual([
    'JNAP mock has no data or rule for http://linksys.com/jnap/router/GetWANStatus3',
  ]);
});

test('a rule that throws is a violation that names the action, not a crash', () => {
  const mock = new JnapMock({
    data: {},
    setRules: {
      'wirelessap/SetRadioSettings': () => {
        throw new Error('radios is not iterable');
      },
    },
    adminPassword: 'e2e-admin',
  });

  const response = mock.handle('http://linksys.com/jnap/wirelessap/SetRadioSettings3', {}, AUTH);

  expect(response.result).toBe('_ErrorMockRule');
  expect(mock.violations).toEqual([
    'JNAP mock rule for http://linksys.com/jnap/wirelessap/SetRadioSettings3 threw: radios is not iterable',
  ]);
});

test('a seeded answer wins over the password check and over a set rule', () => {
  const check = 'http://linksys.com/jnap/core/CheckAdminPassword3';
  const setRadio = 'http://linksys.com/jnap/wirelessap/SetRadioSettings3';
  const mock = new JnapMock({ data: {}, setRules: defaultSetRules, adminPassword: 'e2e-admin' });

  mock.seed({
    [check]: { result: 'ErrorPasswordCheckDelayed', output: { delayTimeRemaining: 30 } },
    [setRadio]: { result: 'ErrorInvalidSSID' },
  });

  expect(mock.handle(check, { adminPassword: 'e2e-admin' }, AUTH)).toEqual({
    result: 'ErrorPasswordCheckDelayed',
    output: { delayTimeRemaining: 30 },
  });
  expect(mock.handle(setRadio, { radios: [] }, AUTH)).toEqual({ result: 'ErrorInvalidSSID' });

  mock.reset();
  expect(mock.handle(check, { adminPassword: 'e2e-admin' }, AUTH).result).toBe('OK');
});
