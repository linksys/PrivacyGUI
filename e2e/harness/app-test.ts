import * as fs from 'fs';
import type { ExternalStub } from './app-routes';
import { suiteBase } from './base';
import { createAppTest } from './fixtures';
import { actionBaseName, type JnapResponse } from './jnap-mock';
import { BUILD_DIR, STUBS_FILE } from './paths';

export const baseData = suiteBase.data;

export const test = createAppTest({
  buildDir: BUILD_DIR,
  data: baseData,
  stubs: readJson<ExternalStub[]>(STUBS_FILE),
});

export function baseAnswer(baseName: string): { action: string; answer: JnapResponse & { output: Record<string, unknown> } } {
  const entry = Object.entries(baseData).find(([action]) => actionBaseName(action) === baseName);
  if (!entry?.[1].output) throw new Error(`the base has no ${baseName}`);
  const answer = structuredClone(entry[1]);
  return { action: entry[0], answer: { ...answer, output: answer.output! } };
}

export function baseOutput(baseName: string): Record<string, unknown> {
  return baseAnswer(baseName).answer.output;
}

function readJson<T>(file: string): T {
  if (!fs.existsSync(file)) throw new Error(`${file} is missing; see the recording section of README.md`);
  return JSON.parse(fs.readFileSync(file, 'utf8')) as T;
}

export { expect } from '@playwright/test';
