import { expectTextOnPage, openAndLogIn, openAppsAndGaming, writeCalls } from '../../harness/app';
import { baseOutput, test, expect } from '../../harness/app-test';
import { clickById, fillById } from '../../harness/flutter';
import { actionBaseName } from '../../harness/jnap-mock';
import { part } from '../../harness/selectors';

test('Apps & Gaming shows the rules of the base, and its save sends the DDNS settings and each rule list', async ({ page, mock }) => {
  const single = (baseOutput('firewall/GetSinglePortForwardingRules').rules as Record<string, any>[])[0];
  const range = (baseOutput('firewall/GetPortRangeForwardingRules').rules as Record<string, any>[])[0];
  const trigger = (baseOutput('firewall/GetPortRangeTriggeringRules').rules as Record<string, any>[])[0];

  await openAndLogIn(page);
  await openAppsAndGaming(page);

  await clickById(page, 'ddns-provider');
  await clickById(page, part('ddns-provider', 'item-dyndns'));
  await fillById(page, 'ddns-username', 'e2e-ddns-user');
  await fillById(page, 'ddns-password', 'e2e-ddns-pass-1');
  await fillById(page, 'ddns-hostname', 'e2e-home.dyndns.org');

  await clickById(page, 'apps-gaming-tab-single-port');
  await expectTextOnPage(page, single.description);
  await clickById(page, part('pf-single', `delete-${single.externalPort}-${single.protocol.toLowerCase()}`));

  await clickById(page, 'apps-gaming-tab-port-range');
  await expectTextOnPage(page, range.description);
  await clickById(page, part('pf-range', `delete-${range.firstExternalPort}-${range.lastExternalPort}-${range.protocol.toLowerCase()}`));

  await clickById(page, 'apps-gaming-tab-port-triggering');
  await expectTextOnPage(page, trigger.description);
  await clickById(
    page,
    part('pf-trigger', `delete-${trigger.firstTriggerPort}-${trigger.lastTriggerPort}-${trigger.firstForwardedPort}-${trigger.lastForwardedPort}`),
  );

  await clickById(page, 'page-save');

  await expect
    .poll(() => writeCalls(mock).map((call) => actionBaseName(call.action)).sort(), { message: 'the save sends each write of the page' })
    .toEqual(['ddns/SetDDNSSettings', 'firewall/SetPortRangeForwardingRules', 'firewall/SetPortRangeTriggeringRules', 'firewall/SetSinglePortForwardingRules']);
  await expectTextOnPage(page, 'Changes saved');
});
