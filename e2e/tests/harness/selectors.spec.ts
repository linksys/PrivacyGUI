import { test, expect } from '@playwright/test';
import { byId, part } from '../../harness/selectors';

test('a part of a component is reached by the component identifier and the part, joined by a hyphen', async ({ page }) => {
  await page.setContent(
    '<div flt-semantics-identifier="internet-ipv4-address">whole</div><div flt-semantics-identifier="internet-ipv4-address-octet-0">octet</div>',
  );

  await expect(byId(page, part('internet-ipv4-address', 'octet-0'))).toHaveText('octet');
});

test('a part takes only a literal identifier the app has as its component', () => {
  // @ts-expect-error an identifier the app does not have fails the type check
  expect(part('internet-no-such-field', 'octet-0')).toBe('internet-no-such-field-octet-0');
});
