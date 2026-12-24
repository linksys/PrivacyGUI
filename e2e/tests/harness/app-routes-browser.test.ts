import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';
import { expect } from '@playwright/test';
import { assertNoViolations } from '../../harness/app-routes';
import { APP_ORIGIN, createAppTest } from '../../harness/fixtures';

const buildDir = fs.mkdtempSync(path.join(os.tmpdir(), 'e2e-routes-'));
fs.writeFileSync(
  path.join(buildDir, 'index.html'),
  `<!doctype html><script>
    fetch('/JNAP/', {
      method: 'POST',
      headers: { 'X-JNAP-Action': 'http://linksys.com/jnap/core/GetDeviceInfo', 'Content-Type': 'application/json' },
      body: '{}',
    }).then((r) => r.json()).then((j) => {
      document.title = j.output.modelNumber;
      if (location.hash === '#redirect') location.assign('https://landing.example');
    }).catch(() => {});
    if (location.hash === '#leak') fetch('https://elsewhere.example/leak').catch(() => {});
    if (location.hash === '#throw') {
      console.log('about to throw');
      setTimeout(() => { throw new Error('boom from the app'); });
    }
    if (location.hash === '#badbody') {
      fetch('/JNAP/', {
        method: 'POST',
        headers: { 'X-JNAP-Action': 'http://linksys.com/jnap/core/GetDeviceInfo', 'Content-Type': 'application/json' },
        body: 'not json',
      }).then((r) => r.json()).then((j) => { document.title = j.result; });
    }
    if (location.hash === '#moved') {
      fetch('/JNAP/', {
        method: 'POST',
        headers: { 'X-JNAP-Action': 'http://linksys.com/jnap/core/GetDeviceInfo', 'Content-Type': 'application/json' },
        body: '{}',
      }).then(() => { document.title = 'answered'; }, () => { document.title = 'no answer'; });
    }
    if (location.hash === '#unknown') {
      fetch('/JNAP/', {
        method: 'POST',
        headers: { 'X-JNAP-Action': 'http://linksys.com/jnap/core/GetUnknownThing', 'Content-Type': 'application/json' },
        body: '{}',
      });
    }
  </script>`,
);

const test = createAppTest({
  buildDir,
  data: { 'http://linksys.com/jnap/core/GetDeviceInfo': { result: 'OK', output: { modelNumber: 'M63TS-EU' } } },
  stubs: [],
});

test('the build is served and /JNAP/ is answered by the mock, in a test that never names the routes', async ({ page }) => {
  await page.goto(APP_ORIGIN);
  await expect(page).toHaveTitle('M63TS-EU');
});

test('an unexpected request is a violation that names the URL', async ({ page, appRoutes }) => {
  await page.goto(`${appRoutes.origin}/#leak`);
  await expect.poll(() => appRoutes.violations).toContain('Unexpected request: GET https://elsewhere.example/leak');
  expect(() => assertNoViolations(appRoutes.violations)).toThrow('https://elsewhere.example/leak');
  appRoutes.violations.length = 0;
});

test('an unexpected request fails the test', async ({ page, appRoutes }) => {
  test.fail();
  await page.goto(`${appRoutes.origin}/#leak`);
  await expect.poll(() => appRoutes.violations.length).toBe(1);
});

test('a navigation the test expects is logged and not followed', async ({ page, appRoutes }) => {
  appRoutes.expectNavigation('https://landing.example');
  await page.goto(`${appRoutes.origin}/#redirect`);
  await expect.poll(() => appRoutes.navigations).toEqual(['https://landing.example/']);
  await expect(page).toHaveURL(`${appRoutes.origin}/#redirect`);
  await expect(page).toHaveTitle('M63TS-EU');
  expect(appRoutes.violations).toEqual([]);
});

test('a navigation the test did not expect is a violation that names the URL', async ({ page, appRoutes }) => {
  await page.goto(`${appRoutes.origin}/#redirect`);
  await expect.poll(() => appRoutes.violations).toEqual(['Unexpected request: GET https://landing.example/']);
  expect(appRoutes.navigations).toEqual([]);
  appRoutes.violations.length = 0;
});

test('a router that moved answers nothing at the old address, and that is no violation', async ({ page, appRoutes, mock }) => {
  mock.moveAway();
  await page.goto(`${appRoutes.origin}/#moved`);
  await expect(page).toHaveTitle('no answer');
  expect(appRoutes.violations).toEqual([]);
  expect(mock.violations).toEqual([]);
});

test('an action with no data or rule is a violation that names the action', async ({ page, appRoutes, mock }) => {
  await page.goto(`${appRoutes.origin}/#unknown`);
  await expect.poll(() => mock.violations).toContain('JNAP mock has no data or rule for http://linksys.com/jnap/core/GetUnknownThing');
  expect(() => assertNoViolations(mock.violations)).toThrow('http://linksys.com/jnap/core/GetUnknownThing');
  mock.violations.length = 0;
});

test('an action with no data or rule fails the test', async ({ page, appRoutes, mock }) => {
  test.fail();
  await page.goto(`${appRoutes.origin}/#unknown`);
  await expect.poll(() => mock.violations.length).toBe(1);
});

test('a JNAP body that is not JSON is a violation that names the action, and is answered', async ({ page, appRoutes }) => {
  await page.goto(`${appRoutes.origin}/#badbody`);
  await expect(page).toHaveTitle('_ErrorMockInvalidRequest');
  expect(appRoutes.violations).toEqual(['JNAP request body is not JSON: http://linksys.com/jnap/core/GetDeviceInfo']);
  appRoutes.violations.length = 0;
});

test('an uncaught page error is recorded with its message', async ({ page, appRoutes, pageLog }) => {
  await page.goto(`${appRoutes.origin}/#throw`);
  await expect.poll(() => pageLog.errors).toEqual(['boom from the app']);
  expect(pageLog.console).toContain('[log] about to throw');
  pageLog.errors.length = 0;
});

test('an uncaught page error fails the test', async ({ page, appRoutes, pageLog }) => {
  test.fail();
  await page.goto(`${appRoutes.origin}/#throw`);
  await expect.poll(() => pageLog.errors.length).toBe(1);
});
