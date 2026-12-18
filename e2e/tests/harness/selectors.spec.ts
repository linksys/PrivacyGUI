import { test, expect } from '@playwright/test';
import { identifierSlug, wifiBandIdentifierKey } from '../../harness/selectors';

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
