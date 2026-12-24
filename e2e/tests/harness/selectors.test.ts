import { test, expect } from '@playwright/test';
import { byId, dhcpReservationIdentifierKey, identifierSlug, macIdentifierKey, part, wifiBandIdentifierKey } from '../../harness/selectors';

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

test('identifierSlug keys a text as the app does', () => {
  expect(identifierSlug('My Wi-Fi 5G')).toBe('my-wi-fi-5g');
  expect(identifierSlug('WPA2/WPA3-Mixed-Personal')).toBe('wpa2-wpa3-mixed-personal');
  expect(identifierSlug('-Both-')).toBe('both');
});

test('wifiBandIdentifierKey keys a radio by its band name, as the Wi-Fi cards do', () => {
  expect(wifiBandIdentifierKey('RADIO_2.4GHz')).toBe('2-4ghz');
  expect(wifiBandIdentifierKey('RADIO_5GHz')).toBe('5ghz');
  expect(wifiBandIdentifierKey('RADIO_5GHz_2')).toBe('5ghz-2');
  expect(wifiBandIdentifierKey('RADIO_6GHz')).toBe('6ghz');
});

test('macIdentifierKey keys a MAC address as the device rows do', () => {
  expect(macIdentifierKey('02:E2:E0:00:00:02')).toBe('02e2e0000002');
  expect(macIdentifierKey('00-00-5e-00-53-01')).toBe('00005e005301');
});

test('dhcpReservationIdentifierKey keys a reservation by its MAC address as the reservation rows do', () => {
  expect(dhcpReservationIdentifierKey('00:00:5E:00:53:01')).toBe('00-00-5e-00-53-01');
});
