import { openApp } from '../../../harness/app';
import { test, expect } from '../../../harness/app-test';
import { byId } from '../../../harness/selectors';
import { bootToPnpValues } from './pnp-seeds';

test('with the three values in their PnP state, boot opens PnP', async ({ page, mock }) => {
  mock.seed(bootToPnpValues());

  await openApp(page);

  await expect(byId(page, 'pnp-admin-password').first(), 'boot opens PnP, at its password prompt').toBeVisible({ timeout: 60_000 });
});

test('with the recorded values, boot opens Login', async ({ page }) => {
  await openApp(page);

  await expect(byId(page, 'login-password').first(), 'boot opens Login').toBeVisible({ timeout: 60_000 });
});
