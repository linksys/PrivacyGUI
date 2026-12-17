import { createHash } from 'crypto';
import { isIPv4, isIPv6 } from 'net';
import type { ExternalStub } from './app-routes';
import { TRANSACTION_ACTION, type JnapCall, type JnapData, type JnapResponse } from './jnap-mock';
import type { CaptureEntry } from './recorder';

type Category = 'serial' | 'ssid' | 'secret' | 'account' | 'name' | 'host' | 'geo' | 'uuid' | 'mac' | 'ipv4' | 'ipv6';

const KEY_RULES: [RegExp, Category][] = [
  [/^serialNumber$/i, 'serial'],
  [/^(?!bssid$)\w*ssid$/i, 'ssid'],
  [/(passphrase|password|psk|wepkey|wpakey|secret|sharedkey|apikey|privatekey|token$)/i, 'secret'],
  [/^(pin|wpsPin|pinCode|session|sessionId|sessionToken)$/i, 'secret'],
  [/(username|servicename|email|emailaddress|accountname)$/i, 'account'],
  [/^(friendlyName|deviceName|userDeviceName)$/i, 'name'],
  [/^hostName$/i, 'host'],
  [/^(city|region|regionName|regionCode|zip|postal|postalCode|isp|org|as|query)$/i, 'geo'],
];
const GEO_NUMBER_KEY = /^(lat|latitude|lon|lng|longitude)$/i;
const WHOLE_VALUE_CATEGORIES: ReadonlySet<Category> = new Set(['name', 'host', 'geo']);
const SUBSTRING_CATEGORIES: ReadonlySet<Category> = new Set(['serial', 'ssid', 'secret', 'account']);
const NAME_PROPERTY = /^(userDeviceName|deviceName|friendlyName|hostName)$/i;
const VERSION_KEY = /version$/i;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const MAC = /\b[0-9A-Fa-f]{2}([:-])(?:[0-9A-Fa-f]{2}\1){4}[0-9A-Fa-f]{2}\b/g;
const IPV4_IN_TEXT = /\b(?:\d{1,3}\.){3}\d{1,3}\b/g;
const IPV6_IN_TEXT = /(?<![0-9A-Za-z])[0-9A-Fa-f:.]{3,}/g;
const MAX_IPV6_LENGTH = 45;
const MIN_EMBEDDED_NAME_LENGTH = 4;
const REPLACEMENT_IPV4_RANGES = ['203.0.113', '198.51.100', '192.0.2'];
const REPLACEMENT_MAC = /^02:E2:E0:/;
const REPLACEMENT_IPV6 = /^(?:2001:db8::|fe80::e2e:)[0-9a-f]+$/i;
const MIN_SUBSTRING_LENGTH = 4;
const URL_BASE = 'https://relative.invalid';

const pad = (n: number, width: number) => String(n).padStart(width, '0');
const hex = (n: number) => n.toString(16).toUpperCase().padStart(2, '0');

const FAKES: Record<Category, (n: number) => string> = {
  serial: (n) => `E2E${pad(n, 10)}`,
  ssid: (n) => `E2E-WiFi-${n}`,
  secret: (n) => `e2e-pass-${pad(n, 4)}`,
  account: (n) => `e2e-account-${n}`,
  name: (n) => `Device ${n}`,
  host: (n) => `e2e-host-${n}`,
  geo: (n) => `e2e-geo-${n}`,
  uuid: (n) => `00000000-0000-4000-8000-${pad(n, 12)}`,
  mac: (n) => `02:E2:E0:${hex(n >> 16)}:${hex((n >> 8) & 255)}:${hex(n & 255)}`,
  ipv4: (n) => {
    const range = REPLACEMENT_IPV4_RANGES[Math.floor((n - 1) / 254)];
    if (!range) throw new Error('sanitize: more public IPv4 addresses than the replacement ranges hold');
    return `${range}.${((n - 1) % 254) + 1}`;
  },
  ipv6: (n) => `2001:db8::${n.toString(16)}`,
};

export interface SensitiveValue {
  value: string;
  anywhere: boolean;
  category: string;
}

export interface StringEntry {
  path: string;
  value: string;
}

class Replacer {
  readonly sensitive = new Map<string, { anywhere: boolean; category: Category }>();
  private readonly maps = new Map<Category, Map<string, string>>();

  replace(category: Category, original: string): string {
    let map = this.maps.get(category);
    if (!map) this.maps.set(category, (map = new Map()));
    const key = category === 'mac' ? normalizeMac(original) : category === 'uuid' ? original.toLowerCase() : original;
    let fake = map.get(key);
    if (!fake) {
      fake = FAKES[category](map.size + 1);
      if (category === 'ipv6' && original.toLowerCase().startsWith('fe80')) fake = `fe80::e2e:${(map.size + 1).toString(16)}`;
      map.set(key, fake);
    }
    this.markSensitive(original, !WHOLE_VALUE_CATEGORIES.has(category), category);
    return category === 'mac' && original.includes('-') ? fake.replace(/:/g, '-') : fake;
  }

  markSensitive(original: string, anywhere: boolean, category: Category): void {
    const known = this.sensitive.get(original);
    this.sensitive.set(original, { anywhere: (known?.anywhere ?? false) || anywhere, category: known?.category ?? category });
  }

  substringOriginals(): [string, string, Category][] {
    const pairs: [string, string, Category][] = [];
    for (const [category, map] of this.maps) {
      if (!SUBSTRING_CATEGORIES.has(category)) continue;
      for (const [original, fake] of map) {
        if (original.length >= MIN_SUBSTRING_LENGTH) pairs.push([original, fake, category]);
      }
    }
    return pairs.sort((a, b) => b[0].length - a[0].length);
  }
}

export function normalizeMac(mac: string): string {
  return mac.toUpperCase().replace(/-/g, ':');
}

export function sha256(value: string): string {
  return createHash('sha256').update(value).digest('hex');
}

function isNameProperty(obj: Record<string, unknown>): boolean {
  return typeof obj.name === 'string' && NAME_PROPERTY.test(obj.name) && typeof obj.value === 'string';
}

export function isSecretKey(key: string): boolean {
  return keyCategory(key) === 'secret';
}

function keyCategory(key: string): Category | undefined {
  return KEY_RULES.find(([pattern]) => pattern.test(key))?.[1];
}

function isPublicIPv4(value: string): boolean {
  if (!isIPv4(value)) return false;
  const [a, b] = value.split('.').map(Number);
  if (a === 10 || a === 127 || a === 0 || a >= 224) return false;
  if (a === 172 && b >= 16 && b <= 31) return false;
  if (a === 192 && b === 168) return false;
  if (a === 169 && b === 254) return false;
  if (a === 255) return false;
  return true;
}

function collectSensitive(value: unknown, replacer: Replacer, key = ''): void {
  if (typeof value === 'string') {
    const category = keyCategory(key);
    if (category && value !== '') replacer.replace(category, value);
  } else if (Array.isArray(value)) {
    value.forEach((item) => collectSensitive(item, replacer, key));
  } else if (value && typeof value === 'object') {
    const obj = value as Record<string, unknown>;
    if (isNameProperty(obj) && obj.value !== '') replacer.replace('name', obj.value as string);
    for (const [k, v] of Object.entries(obj)) collectSensitive(v, replacer, k);
  }
}

function sanitizeString(value: string, replacer: Replacer, key: string): string {
  const category = keyCategory(key);
  if (category && value !== '') return replacer.replace(category, value);
  if (UUID.test(value)) return replacer.replace('uuid', value);
  const addresses = !VERSION_KEY.test(key);
  if (addresses && isPublicIPv4(value)) return replacer.replace('ipv4', value);
  if (addresses && isAddressIPv6(value)) return replacer.replace('ipv6', value);
  return sanitizeText(value, replacer, addresses);
}

function isAddressIPv6(value: string): boolean {
  return isIPv6(value) && value !== '::' && value !== '::1';
}

function longestIPv6(text: string): { start: number; ip: string } | undefined {
  if (!text.includes(':')) return undefined;
  let found: { start: number; ip: string } | undefined;
  for (let start = 0; start < text.length; start++) {
    for (let end = Math.min(text.length, start + MAX_IPV6_LENGTH); end - start > (found?.ip.length ?? 0); end--) {
      const ip = text.slice(start, end);
      if (isAddressIPv6(ip)) {
        found = { start, ip };
        break;
      }
    }
  }
  return found;
}

function mapIPv6Within(text: string, map: (ip: string) => string): string {
  const found = longestIPv6(text);
  if (!found) return text;
  const end = found.start + found.ip.length;
  return mapIPv6Within(text.slice(0, found.start), map) + map(found.ip) + mapIPv6Within(text.slice(end), map);
}

function mapIPv6InText(text: string, map: (ip: string) => string): string {
  return text.replace(IPV6_IN_TEXT, (match) => mapIPv6Within(match, map));
}

function sanitizeText(text: string, replacer: Replacer, addresses = true): string {
  let result = text.replace(MAC, (mac) => replacer.replace('mac', mac));
  if (addresses) {
    result = mapIPv6InText(
      result.replace(IPV4_IN_TEXT, (ip) => (isPublicIPv4(ip) ? replacer.replace('ipv4', ip) : ip)),
      (ip) => replacer.replace('ipv6', ip),
    );
  }
  for (const [original, fake, category] of replacer.substringOriginals()) {
    if (result.includes(original)) {
      replacer.markSensitive(original, true, category);
      result = result.split(original).join(fake);
    }
  }
  return result;
}

function sanitizeValue(value: unknown, replacer: Replacer, key = ''): unknown {
  if (typeof value === 'string') return sanitizeString(value, replacer, key);
  if (typeof value === 'number' && GEO_NUMBER_KEY.test(key)) return 0;
  if (Array.isArray(value)) return value.map((item) => sanitizeValue(item, replacer, key));
  if (value && typeof value === 'object') {
    const obj = value as Record<string, unknown>;
    const out: Record<string, unknown> = {};
    const nameProperty = isNameProperty(obj);
    for (const [k, v] of Object.entries(obj)) {
      out[k] = nameProperty && k === 'value' && v !== '' ? replacer.replace('name', v as string) : sanitizeValue(v, replacer, k);
    }
    return out;
  }
  return value;
}

function urlParts(rawUrl: string): { url: URL; relative: boolean } {
  const relative = rawUrl.startsWith('/');
  return { url: new URL(rawUrl, URL_BASE), relative };
}

function collectUrl(rawUrl: string, replacer: Replacer): void {
  for (const [name, value] of urlParts(rawUrl).url.searchParams) collectSensitive(value, replacer, name);
}

function sanitizeUrl(rawUrl: string, replacer: Replacer): string {
  const { url, relative } = urlParts(rawUrl);
  const params = new URLSearchParams();
  for (const [name, value] of url.searchParams) params.append(name, sanitizeString(value, replacer, name));
  const pathname = url.pathname
    .split('/')
    .map((segment) => {
      const decoded = decodeURIComponent(segment);
      const sanitized = sanitizeText(decoded, replacer);
      return sanitized === decoded ? segment : encodeURIComponent(sanitized).replace(/%3A/gi, ':');
    })
    .join('/');
  const query = params.toString();
  const base = relative ? pathname : `${url.origin}${pathname}`;
  return query ? `${base}?${query}` : base;
}

function jnapPairs(entry: Extract<CaptureEntry, { kind: 'jnap' }>): [string, JnapResponse][] {
  if (entry.action !== TRANSACTION_ACTION) return [[entry.action, entry.response]];
  const items = entry.request as JnapCall[];
  return (entry.response.responses ?? []).map((response, index) => [items[index].action, response]);
}

function decodeBody(stub: Extract<CaptureEntry, { kind: 'http' }>): unknown {
  const text = Buffer.from(stub.bodyBase64, 'base64').toString('utf8');
  return /json/i.test(stub.contentType) ? JSON.parse(text) : text;
}

export interface SanitizedCapture {
  data: JnapData;
  stubs: ExternalStub[];
  sensitive: SensitiveValue[];
  blocked: string[];
  failed: string[];
  errors: string[];
}

export function sanitizeCapture(capture: readonly CaptureEntry[], extraSensitive: readonly string[] = []): SanitizedCapture {
  const replacer = new Replacer();
  for (const value of extraSensitive) if (value) replacer.replace('secret', value);
  for (const entry of capture) {
    if (entry.kind === 'jnap') jnapPairs(entry).forEach(([, response]) => collectSensitive(response, replacer));
    if (entry.kind === 'http') {
      collectUrl(entry.url, replacer);
      if (/json/i.test(entry.contentType)) collectSensitive(decodeBody(entry), replacer);
    }
  }

  const data: JnapData = {};
  const stubs = new Map<string, ExternalStub>();
  const blocked: string[] = [];
  const failed: string[] = [];
  const errors: string[] = [];
  for (const entry of capture) {
    if (entry.kind === 'jnap') {
      for (const [action, response] of jnapPairs(entry)) {
        if (response.result !== 'OK') errors.push(`${action}: ${response.result}`);
        if (response.result === 'OK' || data[action]?.result !== 'OK') data[action] = sanitizeValue(response, replacer) as JnapResponse;
      }
    } else if (entry.kind === 'http') {
      const isText = /json|text|javascript/i.test(entry.contentType);
      const body = /json/i.test(entry.contentType)
        ? JSON.stringify(sanitizeValue(decodeBody(entry), replacer))
        : isText
          ? sanitizeText(decodeBody(entry) as string, replacer)
          : null;
      const url = sanitizeUrl(entry.url, replacer);
      stubs.set(`${entry.method} ${url}`, {
        method: entry.method,
        url,
        status: entry.status,
        contentType: entry.contentType,
        bodyBase64: body === null ? entry.bodyBase64 : Buffer.from(body).toString('base64'),
      });
    } else if (entry.kind === 'blocked') {
      blocked.push(entry.action ?? `${entry.method} ${sanitizeUrl(entry.url, replacer)}`);
    } else {
      failed.push(`${entry.action ?? `${entry.method} ${sanitizeUrl(entry.url, replacer)}`}: ${entry.error}`);
    }
  }

  const sensitive = [...replacer.sensitive].map(([value, { anywhere, category }]) => ({ value, anywhere, category }));
  return { data, stubs: [...stubs.values()], sensitive, blocked, failed, errors };
}

export function stringValues(value: unknown, out: string[] = []): string[] {
  if (typeof value === 'string') out.push(value);
  else if (Array.isArray(value)) value.forEach((item) => stringValues(item, out));
  else if (value && typeof value === 'object') Object.values(value).forEach((item) => stringValues(item, out));
  return out;
}

export function findLeaks(values: readonly string[], sensitive: readonly SensitiveValue[]): string[] {
  return sensitive
    .filter(({ value, anywhere }) => value.length > 0 && values.some((v) => (anywhere ? v.includes(value) : v === value)))
    .map(({ value }) => value);
}

export function stringEntries(value: unknown, path = '', out: StringEntry[] = []): StringEntry[] {
  if (typeof value === 'string') out.push({ path, value });
  else if (Array.isArray(value)) value.forEach((item, index) => stringEntries(item, `${path}[${index}]`, out));
  else if (value && typeof value === 'object') {
    for (const [key, item] of Object.entries(value)) stringEntries(item, path ? `${path}.${key}` : key, out);
  }
  return out;
}

export function findEmbeddedNames(entries: readonly StringEntry[], sensitive: readonly SensitiveValue[]): string[] {
  const names = sensitive.filter(
    ({ value, anywhere, category }) => !anywhere && (category === 'name' || category === 'host') && value.length >= MIN_EMBEDDED_NAME_LENGTH,
  );
  const paths = entries.filter((entry) => names.some(({ value }) => entry.value !== value && entry.value.includes(value))).map((entry) => entry.path);
  return [...new Set(paths)];
}

export function foreignMacs(text: string): string[] {
  return [...new Set(text.match(MAC) ?? [])].filter((mac) => !REPLACEMENT_MAC.test(normalizeMac(mac)));
}

export function ipv6InText(text: string): string[] {
  const found: string[] = [];
  mapIPv6InText(text, (ip) => {
    found.push(ip);
    return ip;
  });
  return found;
}

export function foreignIPv6(text: string): string[] {
  return [...new Set(ipv6InText(text))].filter((ip) => !REPLACEMENT_IPV6.test(ip));
}
