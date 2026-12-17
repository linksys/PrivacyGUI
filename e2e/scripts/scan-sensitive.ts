import * as fs from 'fs';
import { JNAP_DATA_FILE, SENSITIVE_HASHES_FILE, STUBS_FILE } from '../harness/paths';
import { MAC, foreignIPv6, foreignMacs, ipv6InText, normalizeMac, sha256, stringValues } from '../harness/sanitize';

const IPV4 = /\b(?:\d{1,3}\.){3}\d{1,3}\b/g;

function main() {
  if (!fs.existsSync(SENSITIVE_HASHES_FILE)) {
    console.error(`scan: ${SENSITIVE_HASHES_FILE} is missing; it is written by npm run sanitize`);
    process.exit(1);
  }
  const hashes = new Set(fs.readFileSync(SENSITIVE_HASHES_FILE, 'utf8').split('\n').filter(Boolean));
  const stubs = JSON.parse(fs.readFileSync(STUBS_FILE, 'utf8')) as { url: string; bodyBase64: string }[];
  const values = [
    ...stringValues(JSON.parse(fs.readFileSync(JNAP_DATA_FILE, 'utf8'))),
    ...stubs.flatMap((s) => [decodeURIComponent(s.url), Buffer.from(s.bodyBase64, 'base64').toString('utf8')]),
  ];
  const candidates = new Set<string>();
  for (const value of values) {
    candidates.add(value);
    for (const token of value.match(MAC) ?? []) candidates.add(token).add(normalizeMac(token));
    for (const token of value.match(IPV4) ?? []) candidates.add(token);
    for (const token of ipv6InText(value)) candidates.add(token);
  }
  const hits = [...candidates].filter((candidate) => hashes.has(sha256(candidate)));
  const macs = foreignMacs(values.join('\n'));
  const ipv6 = foreignIPv6(values.join('\n'));
  console.log(`scan: ${values.length} values, ${candidates.size} candidates checked against ${hashes.size} recorded sensitive values: ${hits.length === 0 ? 'no match' : `${hits.length} MATCHES`}`);
  console.log(`scan: MAC addresses outside the replacement range: ${macs.length === 0 ? 'none' : macs.length}`);
  console.log(`scan: IPv6 addresses outside the replacement range: ${ipv6.length === 0 ? 'none' : ipv6.length}`);
  if (hits.length > 0 || macs.length > 0 || ipv6.length > 0) process.exit(1);
}

main();
