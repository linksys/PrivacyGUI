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
    }).then((r) => r.json()).then((j) => { document.title = j.output.modelNumber; });
    if (location.hash === '#leak') fetch('https://elsewhere.example/leak').catch(() => {});
    if (location.hash === '#badbody') {
      fetch('/JNAP/', {
        method: 'POST',
        headers: { 'X-JNAP-Action': 'http://linksys.com/jnap/core/GetDeviceInfo', 'Content-Type': 'application/json' },
        body: 'not json',
      }).then((r) => r.json()).then((j) => { document.title = j.result; });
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

test('the build is served and /JNAP/ is answered by the mock, in a spec that never names the routes', async ({ page }) => {
  await page.goto(APP_ORIGIN);
  await expect(page).toHaveTitle('M63TS-EU');
});

test('an unexpected request is a violation that names the URL', async ({ page, appRoutes }) => {
  await page.goto(`${appRoutes.origin}/#leak`);
  await expect.poll(() => appRoutes.violations).toContain('Unexpected request: GET https://elsewhere.example/leak');
  expect(() => assertNoViolations(appRoutes.violations)).toThrow('https://elsewhere.example/leak');
  appRoutes.violations.length = 0;
});

test('an unexpected request fails the spec', async ({ page, appRoutes }) => {
  test.fail();
  await page.goto(`${appRoutes.origin}/#leak`);
  await expect.poll(() => appRoutes.violations.length).toBe(1);
});

test('an action with no data or rule is a violation that names the action', async ({ page, appRoutes, mock }) => {
  await page.goto(`${appRoutes.origin}/#unknown`);
  await expect.poll(() => mock.violations).toContain('JNAP mock has no data or rule for http://linksys.com/jnap/core/GetUnknownThing');
  expect(() => assertNoViolations(mock.violations)).toThrow('http://linksys.com/jnap/core/GetUnknownThing');
  mock.violations.length = 0;
});

test('an action with no data or rule fails the spec', async ({ page, appRoutes, mock }) => {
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
