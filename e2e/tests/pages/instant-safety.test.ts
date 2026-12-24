import { expectTextOnPage, openAndLogIn, openInstantSafety, writeCalls } from '../../harness/app';
import { baseOutput, test, expect } from '../../harness/app-test';
import { clickById } from '../../harness/flutter';
import { actionBaseName } from '../../harness/jnap-mock';
import { byId, part } from '../../harness/selectors';

test('Instant Safety shows it off in the base, and turning OpenDNS on is saved after the restart dialog, answered and shows its success', async ({
  page,
  mock,
}) => {
  const dhcp = baseOutput('router/GetLANSettings').dhcpSettings as Record<string, unknown>;
  expect(dhcp.dnsServer1, 'the base sets no DNS server, so Instant Safety is off').toBeUndefined();

  await openAndLogIn(page);
  await openInstantSafety(page);
  await expect(byId(page, 'instant-safety-enable'), 'the page shows Instant Safety off').toMatchAriaSnapshot('- switch [checked=false]');

  await clickById(page, 'instant-safety-enable');
  await clickById(page, part('instant-safety-provider', 'item-opendns'));
  await clickById(page, 'page-save');
  await clickById(page, 'instant-safety-restart-confirm');

  await expect
    .poll(() => writeCalls(mock).map((call) => actionBaseName(call.action)), { message: 'the save sends SetLANSettings' })
    .toEqual(['router/SetLANSettings']);
  await expectTextOnPage(page, 'Changes saved', 60_000);
});
