import { test, expect } from '@playwright/test';
import { findEmbeddedNames, findLeaks, foreignIPv6, foreignMacs, sanitizeCapture, stringEntries, stringValues } from '../../harness/sanitize';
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
  const values = result.sensitive.map((s) => s.value);
  for (const original of ['19B20M2AB12345', 'Smith Home', 'hunter22', 'AA:BB:CC:44:55:66']) {
    expect(values).toContain(original);
  }
  expect(result.blocked).toEqual([action('wirelessap/SetRadioSettings3')]);
});

test('findLeaks reports a secret left inside a longer value, and a name left as a whole value', () => {
  const values = stringValues({ a: { b: ['ok', 'prefix Smith Home suffix', 'Bob iPhone'] }, hostName: 'Android 14' });
  expect(
    findLeaks(values, [
      { value: 'Smith Home', anywhere: true, category: 'ssid' },
      { value: 'hunter22', anywhere: true, category: 'secret' },
      { value: 'Bob iPhone', anywhere: false, category: 'name' },
      { value: 'Android', anywhere: false, category: 'name' },
      { value: 'host', anywhere: false, category: 'host' },
    ]),
  ).toEqual(['Smith Home', 'Bob iPhone']);
});

test('foreignMacs reports every MAC address outside the replacement range', () => {
  const text = JSON.stringify({ a: '02:E2:E0:00:00:01', b: ['x AA:BB:CC:11:22:33 y', '02-e2-e0-00-00-02'], c: 'aa-bb-cc-44-55-66' });
  expect(foreignMacs(text)).toEqual(['AA:BB:CC:11:22:33', 'aa-bb-cc-44-55-66']);
});

function sanitizeOutput(output: Record<string, unknown>, extra: CaptureEntry[] = []) {
  const result = sanitizeCapture([{ kind: 'jnap', action: action('router/GetThing'), request: {}, response: { result: 'OK', output } }, ...extra]);
  return { result, text: JSON.stringify(result.data) + result.stubs.map((s) => decodeURIComponent(s.url)).join('') };
}

test('account names, tokens, keys, e-mail addresses, PINs and sessions are replaced', () => {
  const { text } = sanitizeOutput({
    pppoeSettings: { username: 'bob@isp.example', password: 'pppoe-pw', serviceName: 'HiNet-Fiber' },
    authToken: 'tok-12345678',
    preSharedKey: 'psk-abcdefgh',
    ownerEmail: 'bob@example.com',
    wpsPin: '12345670',
    sessionId: 'sess-xyz-123',
  });
  for (const original of ['bob@isp.example', 'pppoe-pw', 'HiNet-Fiber', 'tok-12345678', 'psk-abcdefgh', 'bob@example.com', '12345670', 'sess-xyz-123']) {
    expect(text).not.toContain(original);
  }
});

test('an item of an array is replaced by the rule of the array\'s key', () => {
  const { text } = sanitizeOutput({ hostName: ['laptop-bob'], guestSSID: ['Smith Guest'] });
  expect(text).not.toContain('laptop-bob');
  expect(text).not.toContain('Smith Guest');
});

test('a public address inside a longer value is replaced', () => {
  const { text } = sanitizeOutput({
    url: 'http://61.220.1.2:8080/admin',
    dns: '168.95.1.1,168.95.1.2',
    prefix: '2400:1234::1/64',
    firmwareDate: '2026-11-11T10:13:56Z',
    firmwareVersion: '1.0.12.123',
  });
  for (const original of ['61.220.1.2', '168.95.1.1', '168.95.1.2', '2400:1234::1']) expect(text).not.toContain(original);
  expect(text).toContain(':8080/admin');
  expect(text).toContain('/64');
  expect(text).toContain('2026-11-11T10:13:56Z');
  expect(text).toContain('1.0.12.123');
});

test('a device name does not rewrite other values that happen to contain it', () => {
  const { result } = sanitizeOutput({
    devices: [{ friendlyName: 'Android', operatingSystem: 'Android', nodeType: 'Master', model: { manufacturer: 'Apple, Inc.' } }],
    hostName: 'Apple',
  });
  const device = (result.data[action('router/GetThing')].output!.devices as any[])[0];
  expect(device.friendlyName).not.toBe('Android');
  expect(device.operatingSystem).toBe('Android');
  expect(device.nodeType).toBe('Master');
  expect(device.model.manufacturer).toBe('Apple, Inc.');
});

test('only a device-name property has its value replaced', () => {
  const { result } = sanitizeOutput({
    properties: [
      { name: 'userDeviceName', value: 'Bob iPhone' },
      { name: 'domainName', value: 'lan' },
    ],
  });
  const properties = result.data[action('router/GetThing')].output!.properties as { name: string; value: string }[];
  expect(properties[0].value).not.toBe('Bob iPhone');
  expect(properties[1].value).toBe('lan');
});

test('replacement addresses stay valid and distinct however many there are', () => {
  const ips = Array.from({ length: 600 }, (_, i) => `1.2.${Math.floor(i / 250)}.${(i % 250) + 1}`);
  const macs = Array.from({ length: 26_000 }, (_, i) => `AA:BB:CC:${(i >> 16).toString(16).padStart(2, '0')}:${((i >> 8) & 255).toString(16).padStart(2, '0')}:${(i & 255).toString(16).padStart(2, '0')}`.toUpperCase());
  const { result } = sanitizeOutput({ ips, macs });
  const output = result.data[action('router/GetThing')].output!;
  const fakeIps = output.ips as string[];
  const fakeMacs = output.macs as string[];
  expect(new Set(fakeIps).size).toBe(600);
  for (const ip of fakeIps) expect(ip.split('.').every((octet) => Number(octet) >= 0 && Number(octet) <= 255)).toBe(true);
  expect(new Set(fakeMacs).size).toBe(26_000);
  for (const mac of fakeMacs) expect(mac).toMatch(/^02:E2:E0(:[0-9A-F]{2}){3}$/);
});

test('a stub path keeps its encoding where nothing was replaced', () => {
  const { result } = sanitizeOutput({}, [
    {
      kind: 'http',
      method: 'GET',
      url: '/cloud/v1/devices/AA%3ABB%3ACC%3A11%3A22%3A33/a%2Fb',
      status: 200,
      contentType: 'application/json',
      bodyBase64: Buffer.from('{}').toString('base64'),
    },
  ]);
  const url = result.stubs[0].url;
  expect(decodeURIComponent(url)).not.toContain('AA:BB:CC:11:22:33');
  expect(url).toMatch(/^\/cloud\/v1\/devices\/02(:|%3A)E2(:|%3A)E0/);
  expect(url.endsWith('/a%2Fb')).toBe(true);
});

test('a later error does not replace a recorded OK answer, and every error is reported', () => {
  const info = action('core/GetDeviceInfo');
  const wan = action('router/GetWANStatus3');
  const result = sanitizeCapture([
    { kind: 'jnap', action: info, request: {}, response: { result: 'OK', output: { modelNumber: 'M63TS-EU' } } },
    { kind: 'jnap', action: info, request: {}, response: { result: '_ErrorUnauthorized' } },
    { kind: 'jnap', action: wan, request: {}, response: { result: 'ErrorUnexpected' } },
  ]);
  expect(result.data[info]).toEqual({ result: 'OK', output: { modelNumber: 'M63TS-EU' } });
  expect(result.data[wan]).toEqual({ result: 'ErrorUnexpected' });
  expect(result.errors).toEqual([`${info}: _ErrorUnauthorized`, `${wan}: ErrorUnexpected`]);
});

test('an IPv6 address followed by a colon in text is replaced', () => {
  const { text } = sanitizeOutput({ note: 'dns 2400:1234:1::5: up' });
  expect(text).not.toContain('2400:1234:1::5');
  expect(text).toContain(': up');
});


test('only a version field keeps address-like values as they are', () => {
  const { text } = sanitizeOutput({ serverVersionUrl: 'http://61.220.1.2/fw', hardwareVersion: '1.0.12.123' });
  expect(text).not.toContain('61.220.1.2');
  expect(text).toContain('1.0.12.123');
});

test('findEmbeddedNames lists where a device or host name sits inside a longer value, for review', () => {
  const entries = stringEntries({
    devices: [{ friendlyName: 'Device 1', description: 'Peters-MacBook (2)' }],
    os: 'Android 14',
    country: 'TW Taipei',
    host: 'Peters-MacBook',
  });
  expect(
    findEmbeddedNames(entries, [
      { value: 'Peters-MacBook', anywhere: false, category: 'host' },
      { value: 'Android', anywhere: false, category: 'name' },
      { value: 'TW', anywhere: false, category: 'geo' },
      { value: 'Bob', anywhere: false, category: 'name' },
      { value: 'secret-123', anywhere: true, category: 'secret' },
    ]),
  ).toEqual(['devices[0].description', 'os']);
});

test('an IPv6 address right after a colon in text is replaced, and a word before it that does not end in a hex letter is kept', () => {
  const { text } = sanitizeOutput({
    note: 'servers:2001:4860:4860::8888',
    other: 'freeee:2400:1234::1 ok',
    lead: 'x :2400:1234::2',
  });
  for (const original of ['2001:4860:4860::8888', '2400:1234::1', '2400:1234::2']) expect(text).not.toContain(original);
  expect(text).toContain('servers:');
  expect(text).toContain(' ok');
});

test('an IPv6 address in text is replaced whatever sits right before or after it', () => {
  const { result, text } = sanitizeOutput({
    sentence: 'dns 2400:cb00::11.',
    dotted: 'v6 2400:cb00::12.next',
    paren: '(2400:cb00::13)',
    hexWord: 'id=ab2400:cb00::14',
    hexLabel: 'added:2400:cb00::15',
    longHexLabel: 'deadbeef:2400:cb00::16',
    pair: 'a 2400:cb00::17.2400:cb00::18',
    digitWord: 'ip2400:cb00::19',
    hostWord: 'host2001:4860:4860::8888',
  });
  for (let n = 11; n <= 19; n++) expect(text).not.toContain(`2400:cb00::${n}`);
  expect(text).not.toContain('4860');
  const output = result.data[action('router/GetThing')].output as Record<string, string>;
  expect(output.sentence).toMatch(/^dns 2001:db8::[0-9a-f]+\.$/);
  expect(output.dotted).toMatch(/^v6 2001:db8::[0-9a-f]+\.next$/);
  expect(output.paren).toMatch(/^\(2001:db8::[0-9a-f]+\)$/);
  expect(output.pair).toMatch(/^a 2001:db8::[0-9a-f]+\.2001:db8::[0-9a-f]+$/);
  expect(output.digitWord).toMatch(/^ip2001:db8::[0-9a-f]+$/);
  expect(output.hostWord).toMatch(/^host2001:db8::[0-9a-f]+$/);
});

test('no group of an IPv6 address survives in text, whatever surrounds it, and the result passes the IPv6 scan', () => {
  const addresses = ['2400:cb00:7e57:a11:b22:c33:d44:9d1', '2400:cb00:7e57::9d1', 'fe80::7e57:9d1'];
  const before = ['', ' ', '=', '(', '[', ':', 'ip', 'host', 'ab', '9', '1.', 'added:', 'servers:', 'freeee:'];
  const after = ['', '.', ',', ':', ')', ']:443', '/64', '%eth0', 'ms', ' ok', '.next'];
  const output: Record<string, string> = {};
  for (const [a, address] of addresses.entries()) {
    for (const [b, prefix] of before.entries()) {
      for (const [c, suffix] of after.entries()) output[`v${a}-${b}-${c}`] = `${prefix}${address}${suffix}`;
    }
  }
  const sanitized = sanitizeOutput(output).result.data[action('router/GetThing')].output as Record<string, string>;
  const groups = ['2400', 'cb00', '7e57', 'a11', 'b22', 'c33', 'd44', '9d1'];
  for (const [key, value] of Object.entries(sanitized)) {
    expect(groups.filter((group) => value.includes(group)), `${output[key]} became ${value}`).toEqual([]);
    expect(foreignIPv6(value), `${output[key]} became ${value}`).toEqual([]);
  }
});

test('a long run of address characters is sanitized in linear time', () => {
  const started = Date.now();
  sanitizeOutput({ blob: '1:2:3:4:'.repeat(2_500), hex: 'a:'.repeat(5_000) + '1'.repeat(3_000) });
  expect(Date.now() - started).toBeLessThan(3_000);
});

test('foreignIPv6 reports every IPv6 address outside the replacement range, wherever it sits in the text', () => {
  const text = 'ok 2001:db8::1 and fe80::e2e:2. added:2001:db8::3 dns 2400:cb00::1. (fe80::1c2:3) ::1 :: 12:30:45 02:E2:E0:00:00:01';
  expect(foreignIPv6(text)).toEqual(['2400:cb00::1', 'fe80::1c2:3']);
});
