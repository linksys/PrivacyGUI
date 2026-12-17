import * as fs from 'fs';
import { DATA_DIR, JNAP_DATA_FILE, LOCAL_DIR, SENSITIVE_HASHES_FILE, STUBS_FILE } from '../harness/paths';
import type { CaptureEntry } from '../harness/recorder';
import { findEmbeddedNames, findLeaks, foreignIPv6, foreignMacs, sanitizeCapture, sha256, stringEntries } from '../harness/sanitize';

function main() {
  const captureFile = process.argv[2];
  if (!captureFile) {
    console.error('sanitize: usage: npm run sanitize -- <capture.jsonl>');
    process.exit(1);
  }
  const capture = fs
    .readFileSync(captureFile, 'utf8')
    .split('\n')
    .filter(Boolean)
    .map((line) => JSON.parse(line) as CaptureEntry);
  const adminPassword = process.env.E2E_ROUTER_PASSWORD;
  const result = sanitizeCapture(capture, adminPassword ? [adminPassword] : []);

  const sorted = Object.fromEntries(Object.entries(result.data).sort(([a], [b]) => a.localeCompare(b)));
  const stubs = [...result.stubs].sort((a, b) => `${a.method} ${a.url}`.localeCompare(`${b.method} ${b.url}`));
  fs.mkdirSync(DATA_DIR, { recursive: true });
  fs.writeFileSync(JNAP_DATA_FILE, `${JSON.stringify(sorted, null, 2)}\n`);
  fs.writeFileSync(STUBS_FILE, `${JSON.stringify(stubs, null, 2)}\n`);

  fs.mkdirSync(LOCAL_DIR, { recursive: true });
  fs.writeFileSync(SENSITIVE_HASHES_FILE, `${[...new Set(result.sensitive.map((s) => sha256(s.value)))].sort().join('\n')}\n`);

  const entries = [
    ...stringEntries(sorted),
    ...stubs.flatMap((s) => [
      { path: `stub ${s.method} ${s.url.split('?')[0]} url`, value: decodeURIComponent(s.url) },
      { path: `stub ${s.method} ${s.url.split('?')[0]} body`, value: Buffer.from(s.bodyBase64, 'base64').toString('utf8') },
    ]),
  ];
  const written = entries.map((entry) => entry.value);
  const leaks = findLeaks(written, result.sensitive);
  const macs = foreignMacs(written.join('\n'));
  const ipv6 = foreignIPv6(written.join('\n'));
  const embedded = findEmbeddedNames(entries, result.sensitive);
  console.log(`sanitize: ${Object.keys(sorted).length} actions, ${stubs.length} stubs, ${result.sensitive.length} sensitive values replaced`);
  console.log(`sanitize: blocked during recording: ${result.blocked.length === 0 ? 'none' : result.blocked.join(', ')}`);
  console.log(`sanitize: failed during recording: ${result.failed.length === 0 ? 'none' : result.failed.join(', ')}`);
  console.log(`sanitize: error answers recorded (an OK answer of the same action is kept): ${result.errors.length === 0 ? 'none' : result.errors.join(', ')}`);
  console.log(`sanitize: plaintext scan of the written data: ${leaks.length === 0 ? 'no leak' : `${leaks.length} LEAKS`}`);
  console.log(`sanitize: MAC addresses outside the replacement range: ${macs.length === 0 ? 'none' : macs.length}`);
  console.log(`sanitize: IPv6 addresses outside the replacement range: ${ipv6.length === 0 ? 'none' : ipv6.length}`);
  console.log(`sanitize: names found inside other values, read them before committing: ${embedded.length === 0 ? 'none' : embedded.length}`);
  for (const path of embedded) console.log(`  ${path}`);
  if (leaks.length > 0 || macs.length > 0 || ipv6.length > 0) process.exit(1);
}

main();
