import {
  baseNames,
  chooseInternetConnectionType,
  expectTextOnPage,
  openAndLogIn,
  openInternetSettings,
  saveInternetSettings,
  writeCalls,
} from '../../harness/app';
import { baseOutput, test, expect } from '../../harness/app-test';
import type { JnapCall } from '../../harness/jnap-mock';

test('Internet settings shows the WAN type of the base, and a switch to Bridge is answered with the address the app goes to', async ({
  page,
  mock,
  appRoutes,
}) => {
  const wanType = baseOutput('router/GetWANSettings').wanType as string;
  const redirection = `https://${baseOutput('router/GetLANSettings').hostName as string}.local/`;
  appRoutes.expectNavigation(redirection);

  await openAndLogIn(page);
  await openInternetSettings(page);
  await expectTextOnPage(page, wanType);

  await chooseInternetConnectionType(page, 'bridge');
  await saveInternetSettings(page);

  await expect.poll(() => appRoutes.navigations, { message: 'the app goes to the address the router answers with' }).toEqual([redirection]);
  const [save] = writeCalls(mock);
  expect(baseNames(save.request as JnapCall[]).sort(), 'the save sends each write of the page').toEqual([
    'router/SetIPv6Settings',
    'router/SetMACAddressCloneSettings',
    'router/SetWANSettings',
    'ui/SetRemoteSetting',
  ]);
  expect(writeCalls(mock), 'the save is one write call').toHaveLength(1);
});
