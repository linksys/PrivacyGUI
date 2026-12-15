import * as fs from 'fs';
import { JNAP_DATA_FILE, SENSITIVE_HASHES_FILE, STUBS_FILE } from '../harness/paths';
import { MAC, foreignMacs, normalizeMac, sha256 } from '../harness/sanitize';

const IPV4 = /\b(?:\d{1,3}\.){3}\d{1,3}\b/g;

function strings(value: unknown, out: string[]): string[] {
  if (typeof value === 'string') out.push(value);
  else if (Array.isArray(value)) value.forEach((v) => strings(v, out));
  else if (value && typeof value === 'object') Object.values(value).forEach((v) => strings(v, out));
  return out;
}

function main() {
  if (!fs.existsSync(SENSITIVE_HASHES_FILE)) {
    console.error(`scan: ${SENSITIVE_HASHES_FILE} is missing; it is written by npm run sanitize`);
    process.exit(1);
  }
  const hashes = new Set(fs.readFileSync(SENSITIVE_HASHES_FILE, 'utf8').split('\n').filter(Boolean));
  const stubs = JSON.parse(fs.readFileSync(STUBS_FILE, 'utf8')) as { url: string; bodyBase64: string }[];
  const values = [
    ...strings(JSON.parse(fs.readFileSync(JNAP_DATA_FILE, 'utf8')), []),
    ...stubs.flatMap((s) => [decodeURIComponent(s.url), Buffer.from(s.bodyBase64, 'base64').toString('utf8')]),
  ];
  const candidates = new Set<string>();
  for (const value of values) {
    candidates.add(value);
    for (const token of value.match(MAC) ?? []) candidates.add(token).add(normalizeMac(token));
    for (const token of value.match(IPV4) ?? []) candidates.add(token);
  }
  const hits = [...candidates].filter((candidate) => hashes.has(sha256(candidate)));
  const macs = foreignMacs(values.join('\n'));
  console.log(`scan: ${values.length} values, ${candidates.size} candidates checked against ${hashes.size} recorded sensitive values: ${hits.length === 0 ? 'no match' : `${hits.length} MATCHES`}`);
  console.log(`scan: MAC addresses outside the replacement range: ${macs.length === 0 ? 'none' : macs.length}`);
  if (hits.length > 0 || macs.length > 0) process.exit(1);
}

main();
