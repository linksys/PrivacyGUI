import { test, expect } from '@playwright/test';
import { JnapMock } from '../../harness/jnap-mock';
import { defaultSetRules } from '../../harness/set-rules';

const GET_DEVICE_INFO = 'http://linksys.com/jnap/core/GetDeviceInfo';
const TRANSACTION = 'http://linksys.com/jnap/core/Transaction';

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
    {},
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
    {},
  );

  expect(setResponse).toEqual({ result: 'OK', output: {} });
  expect(mock.handle(getRadioInfo, {}, {}).output).toEqual({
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
    {},
  );

  expect(mock.handle(getGuest, {}, {}).output).toEqual({
    isGuestNetworkACaptivePortal: false,
    isGuestNetworkEnabled: true,
    maxSimultaneousGuests: 50,
    radios: [
      { radioID: 'RADIO_2.4GHz', isEnabled: true, broadcastGuestSSID: true, guestSSID: 'New-Guest', guestWPAPassphrase: 'new-pass', canEnableRadio: true },
    ],
  });
});

test('a firmware check is answered, and an install is a violation', () => {
  const mock = new JnapMock({ data: {}, setRules: defaultSetRules, adminPassword: 'e2e-admin' });
  const updateNow = 'http://linksys.com/jnap/nodes/firmwareupdate/UpdateFirmwareNow';

  expect(mock.handle(updateNow, { onlyCheck: true }, {})).toEqual({ result: 'OK', output: {} });
  expect(mock.violations).toEqual([]);

  mock.handle(updateNow, { onlyCheck: false }, {});
  expect(mock.violations).toEqual([`JNAP mock has no rule for ${updateNow} without onlyCheck`]);
});

test('a call with the wrong admin password is unauthorized, the right one is answered', () => {
  const mock = new JnapMock({
    data: { [GET_DEVICE_INFO]: { result: 'OK', output: { modelNumber: 'M63TS-EU' } } },
    adminPassword: 'e2e-admin',
  });
  const basic = (password: string) => `Basic ${Buffer.from(`admin:${password}`).toString('base64')}`;

  expect(mock.handle(GET_DEVICE_INFO, {}, { 'x-jnap-authorization': basic('wrong') }).result).toBe(
    '_ErrorUnauthorized',
  );
  expect(mock.handle(GET_DEVICE_INFO, {}, { 'X-JNAP-Authorization': basic('e2e-admin') }).result).toBe('OK');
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

  const response = mock.handle('http://linksys.com/jnap/wirelessap/SetRadioSettings3', {}, {});

  expect(response.result).toBe('_ErrorMockRule');
  expect(mock.violations).toEqual([
    'JNAP mock rule for http://linksys.com/jnap/wirelessap/SetRadioSettings3 threw: radios is not iterable',
  ]);
});
