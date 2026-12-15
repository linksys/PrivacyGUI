import { createHash } from 'crypto';
import { isIPv4, isIPv6 } from 'net';
import type { ExternalStub } from './app-routes';
import { TRANSACTION_ACTION, type JnapCall, type JnapData, type JnapResponse } from './jnap-mock';
import type { CaptureEntry } from './recorder';

type Category = 'serial' | 'ssid' | 'secret' | 'name' | 'host' | 'geo' | 'uuid' | 'mac' | 'ipv4' | 'ipv6';

const KEY_RULES: [RegExp, Category][] = [
  [/^serialNumber$/i, 'serial'],
  [/^(?!bssid$)\w*ssid$/i, 'ssid'],
  [/(passphrase|password|psk|wepkey|wpakey|secret)/i, 'secret'],
  [/^(friendlyName|deviceName|userDeviceName)$/i, 'name'],
  [/^hostName$/i, 'host'],
  [/^(city|region|regionName|regionCode|zip|postal|postalCode|isp|org|as|query)$/i, 'geo'],
];
const GEO_NUMBER_KEY = /^(lat|latitude|lon|lng|longitude)$/i;
const SUBSTRING_CATEGORIES: ReadonlySet<Category> = new Set(['serial', 'ssid', 'secret', 'name', 'host', 'geo']);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const MAC = /\b[0-9A-Fa-f]{2}([:-])(?:[0-9A-Fa-f]{2}\1){4}[0-9A-Fa-f]{2}\b/g;
const REPLACEMENT_MAC = /^02:E2:E0:/;
const MIN_SUBSTRING_LENGTH = 4;
const URL_BASE = 'https://relative.invalid';

const pad = (n: number, width: number) => String(n).padStart(width, '0');

const FAKES: Record<Category, (n: number) => string> = {
  serial: (n) => `E2E${pad(n, 10)}`,
  ssid: (n) => `E2E-WiFi-${n}`,
  secret: (n) => `e2e-pass-${pad(n, 4)}`,
  name: (n) => `Device ${n}`,
  host: (n) => `e2e-host-${n}`,
  geo: (n) => `e2e-geo-${n}`,
  uuid: (n) => `00000000-0000-4000-8000-${pad(n, 12)}`,
  mac: (n) => `02:E2:E0:00:${pad(Math.floor(n / 256), 2)}:${(n % 256).toString(16).toUpperCase().padStart(2, '0')}`,
  ipv4: (n) => (n <= 254 ? `203.0.113.${n}` : `198.51.100.${n - 254}`),
  ipv6: (n) => `2001:db8::${n.toString(16)}`,
};

class Replacer {
  readonly sensitive = new Set<string>();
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
    this.sensitive.add(original);
    return category === 'mac' && original.includes('-') ? fake.replace(/:/g, '-') : fake;
  }

  substringOriginals(): [string, string][] {
    const pairs: [string, string][] = [];
    for (const [category, map] of this.maps) {
      if (!SUBSTRING_CATEGORIES.has(category)) continue;
      for (const [original, fake] of map) {
        if (original.length >= MIN_SUBSTRING_LENGTH) pairs.push([original, fake]);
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
  return typeof obj.name === 'string' && /name/i.test(obj.name) && typeof obj.value === 'string';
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
    value.forEach((item) => collectSensitive(item, replacer));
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
  if (isPublicIPv4(value)) return replacer.replace('ipv4', value);
  if (isIPv6(value) && value !== '::' && value !== '::1') return replacer.replace('ipv6', value);
  return sanitizeText(value, replacer);
}

function sanitizeText(text: string, replacer: Replacer): string {
  let result = text.replace(MAC, (mac) => replacer.replace('mac', mac));
  for (const [original, fake] of replacer.substringOriginals()) {
    if (result.includes(original)) {
      replacer.sensitive.add(original);
      result = result.split(original).join(fake);
    }
  }
  return result;
}

function sanitizeValue(value: unknown, replacer: Replacer, key = ''): unknown {
  if (typeof value === 'string') return sanitizeString(value, replacer, key);
  if (typeof value === 'number' && GEO_NUMBER_KEY.test(key)) return 0;
  if (Array.isArray(value)) return value.map((item) => sanitizeValue(item, replacer));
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
  const pathname = sanitizeText(decodeURIComponent(url.pathname), replacer);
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
  sensitive: string[];
  blocked: string[];
  failed: string[];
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
  for (const entry of capture) {
    if (entry.kind === 'jnap') {
      for (const [action, response] of jnapPairs(entry)) data[action] = sanitizeValue(response, replacer) as JnapResponse;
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

  return { data, stubs: [...stubs.values()], sensitive: [...replacer.sensitive], blocked, failed };
}

export function findLeaks(text: string, originals: readonly string[]): string[] {
  return originals.filter((original) => original.length > 0 && text.includes(original));
}

export function foreignMacs(text: string): string[] {
  return [...new Set(text.match(MAC) ?? [])].filter((mac) => !REPLACEMENT_MAC.test(normalizeMac(mac)));
}
