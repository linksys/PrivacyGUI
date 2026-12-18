import * as fs from 'fs';
import type { ExternalStub } from './app-routes';
import { createAppTest } from './fixtures';
import { actionBaseName, type JnapData, type JnapResponse } from './jnap-mock';
import { BUILD_DIR, JNAP_DATA_FILE, STUBS_FILE } from './paths';

export const recordedData = readJson<JnapData>(JNAP_DATA_FILE);

export const test = createAppTest({
  buildDir: BUILD_DIR,
  data: recordedData,
  stubs: readJson<ExternalStub[]>(STUBS_FILE),
});

export function recordedAnswer(baseName: string): { action: string; answer: JnapResponse & { output: Record<string, unknown> } } {
  const entry = Object.entries(recordedData).find(([action]) => actionBaseName(action) === baseName);
  if (!entry?.[1].output) throw new Error(`the recorded data has no ${baseName}`);
  return { action: entry[0], answer: { ...entry[1], output: entry[1].output } };
}

export function recordedOutput(baseName: string): Record<string, unknown> {
  return recordedAnswer(baseName).answer.output;
}

function readJson<T>(file: string): T {
  if (!fs.existsSync(file)) throw new Error(`${file} is missing; record and sanitize first (see README)`);
  return JSON.parse(fs.readFileSync(file, 'utf8')) as T;
}

export { expect } from '@playwright/test';
