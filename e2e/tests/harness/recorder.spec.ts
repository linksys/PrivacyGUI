import { test, expect } from '@playwright/test';
import { recordingDecision } from '../../harness/recorder';

const ORIGIN = 'https://192.168.1.1';
const options = { origin: ORIGIN, buildFiles: new Set(['/index.html', '/main.dart.js']) };
const JNAP = `${ORIGIN}/JNAP/`;
const action = (name: string) => `http://linksys.com/jnap/${name}`;

test('a read action is forwarded to the router', () => {
  for (const name of ['core/GetDeviceInfo', 'core/IsAdminPasswordDefault', 'core/CheckAdminPassword']) {
    expect(recordingDecision('POST', JNAP, action(name), {}, options)).toBe('forward-jnap');
  }
});

test('a Set, or any other action that is not a read, is blocked', () => {
  for (const name of ['wirelessap/SetRadioSettings3', 'core/Reboot2', 'core/FactoryReset', 'firewall/DeleteRule']) {
    expect(recordingDecision('POST', JNAP, action(name), {}, options)).toBe('block');
  }
});

test('a transaction is forwarded only when every action in it is a read', () => {
  const reads = [{ action: action('core/GetDeviceInfo'), request: {} }];
  const withSet = [...reads, { action: action('wirelessap/SetRadioSettings3'), request: {} }];
  expect(recordingDecision('POST', JNAP, action('core/Transaction'), reads, options)).toBe('forward-jnap');
  expect(recordingDecision('POST', JNAP, action('core/Transaction'), withSet, options)).toBe('block');
});

test('this build is served locally, other GETs are forwarded, anything else is blocked', () => {
  expect(recordingDecision('GET', `${ORIGIN}/main.dart.js`, '', null, options)).toBe('static');
  expect(recordingDecision('GET', `${ORIGIN}/`, '', null, options)).toBe('static');
  expect(recordingDecision('GET', `${ORIGIN}/cloud/status.json`, '', null, options)).toBe('forward-http');
  expect(recordingDecision('GET', 'https://cloud.example.com/geo', '', null, options)).toBe('forward-http');
  expect(recordingDecision('POST', `${ORIGIN}/jcgi/`, '', null, options)).toBe('block');
  expect(recordingDecision('PUT', 'https://cloud.example.com/geo', '', null, options)).toBe('block');
});

test('a same-origin GET reaches the router only under /assets/ or /cloud/', () => {
  expect(recordingDecision('GET', `${ORIGIN}/assets/assets/resources/versions.json`, '', null, options)).toBe('forward-http');
  expect(recordingDecision('GET', `${ORIGIN}/cloud/v1/guardians/devices/tokens?serialNumber=x`, '', null, options)).toBe('forward-http');
  expect(recordingDecision('GET', `${ORIGIN}/cgi-bin/sysinfo.cgi`, '', null, options)).toBe('block');
  expect(recordingDecision('GET', `${ORIGIN}/jcgi/`, '', null, options)).toBe('block');
  expect(recordingDecision('GET', `${ORIGIN}/cloudy`, '', null, options)).toBe('block');
});
