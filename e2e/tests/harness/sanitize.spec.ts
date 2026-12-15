import { test, expect } from '@playwright/test';
import { findLeaks, foreignMacs, sanitizeCapture } from '../../harness/sanitize';
import type { CaptureEntry } from '../../harness/recorder';

const action = (name: string) => `http://linksys.com/jnap/${name}`;
const DEVICE_ID = '6f1c2a90-3b4d-4e5f-8a9b-0c1d2e3f4a5b';

const capture: CaptureEntry[] = [
  {
    kind: 'jnap',
    action: action('core/GetDeviceInfo'),
    request: {},
    response: {
      result: 'OK',
      output: { serialNumber: '19B20M2AB12345', modelNumber: 'M63TS-EU', description: 'Router 19B20M2AB12345' },
    },
  },
  {
    kind: 'jnap',
    action: action('core/Transaction'),
    request: [
      { action: action('wirelessap/GetRadioInfo3'), request: {} },
      { action: action('devicelist/GetDevices3'), request: {} },
      { action: action('router/GetWANStatus3'), request: {} },
    ],
    response: {
      result: 'OK',
      responses: [
        {
          result: 'OK',
          output: {
            radios: [
              { radioID: 'RADIO_2.4GHz', bssid: 'AA:BB:CC:11:22:33', settings: { ssid: 'Smith Home', wpaPersonalSettings: { passphrase: 'hunter22' } } },
              { radioID: 'RADIO_5GHz', bssid: 'AA:BB:CC:11:22:34', settings: { ssid: 'Smith Home', wpaPersonalSettings: { passphrase: 'hunter22' } } },
            ],
          },
        },
        {
          result: 'OK',
          output: {
            devices: [
              {
                deviceID: DEVICE_ID,
                friendlyName: 'Bob iPhone',
                properties: [{ name: 'userDeviceName', value: 'Bob iPhone' }],
                knownInterfaces: [{ macAddress: 'AA:BB:CC:44:55:66' }],
                connections: [{ macAddress: 'AA:BB:CC:44:55:66', ipAddress: '192.168.1.23', ipv6Address: 'fe80::a8bb:ccff:fe44:5566' }],
              },
            ],
          },
        },
        {
          result: 'OK',
          output: { wanConnection: { ipAddress: '61.220.1.2', gateway: '61.220.1.1', dnsServer1: '168.95.1.1' }, hostName: 'Linksys12345' },
        },
      ],
    },
  },
  {
    kind: 'http',
    method: 'GET',
    url: 'https://geo.example.com/json',
    status: 200,
    contentType: 'application/json',
    bodyBase64: Buffer.from(JSON.stringify({ ip: '61.220.1.2', city: 'Taipei', countryCode: 'TW' })).toString('base64'),
  },
  {
    kind: 'http',
    method: 'GET',
    url: '/cloud/v1/guardians/devices/tokens?serialNumber=19B20M2AB12345&macAddress=AA%3ABB%3ACC%3A11%3A22%3A33',
    status: 500,
    contentType: 'application/json',
    bodyBase64: Buffer.from('{}').toString('base64'),
  },
  { kind: 'blocked', method: 'POST', url: 'https://192.168.1.1/JNAP/', action: action('wirelessap/SetRadioSettings3') },
];

const ORIGINALS = [
  '19B20M2AB12345',
  'AA:BB:CC:11:22:33',
  'AA:BB:CC:44:55:66',
  'Smith Home',
  'hunter22',
  'Bob iPhone',
  DEVICE_ID,
  '61.220.1.2',
  '61.220.1.1',
  '168.95.1.1',
  'fe80::a8bb:ccff:fe44:5566',
  'Linksys12345',
  'Taipei',
];

test('none of the recorded router\'s values survive, in the data or the stubs', () => {
  const result = sanitizeCapture(capture);
  const text = JSON.stringify(result.data) + result.stubs.map((s) => Buffer.from(s.bodyBase64, 'base64').toString('utf8')).join('');
  for (const original of ORIGINALS) expect(text).not.toContain(original);
});

test('a stub URL is sanitized with the same replacements as the data, encoded or not', () => {
  const { data, stubs } = sanitizeCapture(capture);
  const token = stubs.find((s) => s.url.startsWith('/cloud/v1/guardians/devices/tokens'))!;
  const params = new URL(token.url, 'https://router.test').searchParams;
  expect(token.url).not.toContain('19B20M2AB12345');
  expect(decodeURIComponent(token.url)).not.toContain('AA:BB:CC:11:22:33');
  expect(params.get('serialNumber')).toBe(data[action('core/GetDeviceInfo')].output!.serialNumber);
  const radios = data[action('wirelessap/GetRadioInfo3')].output!.radios as any[];
  expect(params.get('macAddress')).toBe(radios[0].bssid);
});

test('a device ID becomes the same replacement whatever its letter case', () => {
  const upper = DEVICE_ID.toUpperCase();
  const result = sanitizeCapture([
    ...capture,
    {
      kind: 'http',
      method: 'GET',
      url: `/cloud/v1/devices?uuid=${upper}`,
      status: 200,
      contentType: 'application/json',
      bodyBase64: Buffer.from('{}').toString('base64'),
    },
  ]);
  const device = (result.data[action('devicelist/GetDevices3')].output!.devices as any[])[0];
  const stub = result.stubs.find((s) => s.url.startsWith('/cloud/v1/devices'))!;
  expect(new URL(stub.url, 'https://router.test').searchParams.get('uuid')).toBe(device.deviceID);
  expect(stub.url).not.toContain(upper);
});

test('a transaction is split into its actions, and what is not sensitive is kept', () => {
  const { data } = sanitizeCapture(capture);
  expect(Object.keys(data).sort()).toEqual([
    action('core/GetDeviceInfo'),
    action('devicelist/GetDevices3'),
    action('router/GetWANStatus3'),
    action('wirelessap/GetRadioInfo3'),
  ]);
  expect(data[action('core/GetDeviceInfo')].output!.modelNumber).toBe('M63TS-EU');
  const device = (data[action('devicelist/GetDevices3')].output!.devices as any[])[0];
  expect(device.connections[0].ipAddress).toBe('192.168.1.23');
});

test('one original value always becomes the same replacement', () => {
  const { data } = sanitizeCapture(capture);
  const radios = data[action('wirelessap/GetRadioInfo3')].output!.radios as any[];
  expect(radios[0].settings.ssid).toBe(radios[1].settings.ssid);
  expect(radios[0].settings.wpaPersonalSettings.passphrase).toBe(radios[1].settings.wpaPersonalSettings.passphrase);
  expect(radios[0].bssid).not.toBe(radios[1].bssid);
  const device = (data[action('devicelist/GetDevices3')].output!.devices as any[])[0];
  expect(device.knownInterfaces[0].macAddress).toBe(device.connections[0].macAddress);
  expect(device.knownInterfaces[0].macAddress).toMatch(/^([0-9A-F]{2}:){5}[0-9A-F]{2}$/);
});

test('the sensitive values found are reported, and a blocked call is not data', () => {
  const result = sanitizeCapture(capture);
  for (const original of ['19B20M2AB12345', 'Smith Home', 'hunter22', 'AA:BB:CC:44:55:66']) {
    expect(result.sensitive).toContain(original);
  }
  expect(result.blocked).toEqual([action('wirelessap/SetRadioSettings3')]);
});

test('findLeaks reports a sensitive value left anywhere, even inside a longer string', () => {
  const data = { a: { b: ['ok', 'prefix Smith Home suffix'] } };
  expect(findLeaks(JSON.stringify(data), ['Smith Home', 'hunter22'])).toEqual(['Smith Home']);
  expect(findLeaks(JSON.stringify({ a: 'clean' }), ['Smith Home'])).toEqual([]);
});

test('foreignMacs reports every MAC address outside the replacement range', () => {
  const text = JSON.stringify({ a: '02:E2:E0:00:00:01', b: ['x AA:BB:CC:11:22:33 y', '02-e2-e0-00-00-02'], c: 'aa-bb-cc-44-55-66' });
  expect(foreignMacs(text)).toEqual(['AA:BB:CC:11:22:33', 'aa-bb-cc-44-55-66']);
});
