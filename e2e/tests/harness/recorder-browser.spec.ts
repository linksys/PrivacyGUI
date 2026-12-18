import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';
import { test, expect } from '@playwright/test';
import { installRecordingRoutes, type CaptureEntry, type Upstream } from '../../harness/recorder';

const ORIGIN = 'https://router.test';
const GET = 'http://linksys.com/jnap/core/GetDeviceInfo';
const SET = 'http://linksys.com/jnap/wirelessap/SetRadioSettings3';

const buildDir = fs.mkdtempSync(path.join(os.tmpdir(), 'e2e-recorder-'));
const blankBuildDir = fs.mkdtempSync(path.join(os.tmpdir(), 'e2e-recorder-blank-'));
fs.writeFileSync(path.join(blankBuildDir, 'index.html'), '<!doctype html><title>blank</title>');
fs.writeFileSync(
  path.join(buildDir, 'index.html'),
  `<!doctype html><script>
    const call = (action) => fetch('/JNAP/', {
      method: 'POST',
      headers: { 'X-JNAP-Action': action, 'X-JNAP-Authorization': 'Basic c2VjcmV0', 'Content-Type': 'application/json' },
      body: JSON.stringify({ radios: [] }),
    }).then((r) => r.json());
    Promise.all([call('${GET}'), call('${SET}')]).then(([get, set]) => {
      document.title = get.result + '/' + set.result;
    });
  </script>`,
);

test('a request the router fails is captured as failed and the recording goes on', async ({ context, page }) => {
  const upstream: Upstream = async (request) => {
    if ((request.headers()['x-jnap-action'] ?? '') === SET) throw new Error('should never be asked');
    throw new Error('connect ETIMEDOUT');
  };
  const captured: CaptureEntry[] = [];

  await installRecordingRoutes(context, { origin: ORIGIN, buildDir, upstream, capture: (entry) => captured.push(entry) });
  await page.goto(ORIGIN);

  await expect.poll(() => captured.length).toBe(2);
  expect(captured).toContainEqual({ kind: 'failed', method: 'POST', url: `${ORIGIN}/JNAP/`, action: GET, error: 'connect ETIMEDOUT' });
});

test('during a recording a Set is blocked and never reaches the router; nothing captured holds a header', async ({ context, page }) => {
  const reachedUpstream: string[] = [];
  const upstream: Upstream = async (request) => {
    reachedUpstream.push(request.headers()['x-jnap-action'] ?? request.url());
    return { status: 200, contentType: 'application/json', body: Buffer.from(JSON.stringify({ result: 'OK', output: { modelNumber: 'M63TS-EU' } })) };
  };
  const captured: CaptureEntry[] = [];

  await installRecordingRoutes(context, { origin: ORIGIN, buildDir, upstream, capture: (entry) => captured.push(entry) });
  await page.goto(ORIGIN);

  await expect(page).toHaveTitle('OK/_ErrorBlockedByRecorder');
  expect(reachedUpstream).toEqual([GET]);
  expect([...captured].sort((a, b) => a.kind.localeCompare(b.kind))).toEqual([
    { kind: 'blocked', method: 'POST', url: `${ORIGIN}/JNAP/`, action: SET },
    { kind: 'jnap', action: GET, request: { radios: [] }, response: { result: 'OK', output: { modelNumber: 'M63TS-EU' } } },
  ]);
  expect(JSON.stringify(captured)).not.toContain('c2VjcmV0');
});

test('a body that is not JSON neither hangs the request nor stops the recording', async ({ context, page }) => {
  const upstream: Upstream = async () => ({ status: 502, contentType: 'text/html', body: Buffer.from('<h1>502 Bad Gateway</h1>') });
  const captured: CaptureEntry[] = [];
  await installRecordingRoutes(context, { origin: ORIGIN, buildDir: blankBuildDir, upstream, capture: (entry) => captured.push(entry) });
  await page.goto(ORIGIN);

  const results = await page.evaluate(async (get) => {
    const form = await fetch('/cgi-bin/upload', { method: 'POST', body: 'a=1&b=2' }).then(() => 'answered', () => 'aborted');
    const html = await fetch('/JNAP/', {
      method: 'POST',
      headers: { 'X-JNAP-Action': get, 'Content-Type': 'application/json' },
      body: '{}',
    }).then((r) => r.status);
    return { form, html };
  }, GET);

  expect(results).toEqual({ form: 'aborted', html: 502 });
  expect(captured).toEqual([
    { kind: 'blocked', method: 'POST', url: `${ORIGIN}/cgi-bin/upload` },
    { kind: 'failed', method: 'POST', url: `${ORIGIN}/JNAP/`, action: GET, error: 'the router answered 502 with a body that is not JSON' },
  ]);
});

test('a password or PIN sent in a request body is redacted before it is captured', async ({ context, page }) => {
  const check = 'http://linksys.com/jnap/core/CheckAdminPassword3';
  const upstream: Upstream = async () => ({ status: 200, contentType: 'application/json', body: Buffer.from('{"result":"OK","output":{"isPasswordValid":true}}') });
  const captured: CaptureEntry[] = [];
  await installRecordingRoutes(context, { origin: ORIGIN, buildDir: blankBuildDir, upstream, capture: (entry) => captured.push(entry) });
  await page.goto(ORIGIN);

  await page.evaluate(async (action) => {
    await fetch('/JNAP/', {
      method: 'POST',
      headers: { 'X-JNAP-Action': action, 'Content-Type': 'application/json' },
      body: JSON.stringify({ adminPassword: 'hunter22-admin', wpsPin: 12345670, passwords: ['old-pass-1', 98765], keepMe: 'visible' }),
    });
  }, check);

  expect(captured).toEqual([
    {
      kind: 'jnap',
      action: check,
      request: { adminPassword: '<redacted>', wpsPin: '<redacted>', passwords: ['<redacted>', '<redacted>'], keepMe: 'visible' },
      response: { result: 'OK', output: { isPasswordValid: true } },
    },
  ]);
  expect(JSON.stringify(captured)).not.toContain('hunter22-admin');
  expect(JSON.stringify(captured)).not.toContain('12345670');
  expect(JSON.stringify(captured)).not.toContain('old-pass-1');
  expect(JSON.stringify(captured)).not.toContain('98765');
});
