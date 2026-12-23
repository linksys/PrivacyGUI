import type { JnapData, JnapResponse } from '../jnap-mock';

export interface SourcedAnswer {
  source: string;
  answer: JnapResponse;
}

export type SourcedAnswers = Record<string, SourcedAnswer>;

export interface Base {
  data: JnapData;
  sources: Record<string, string>;
}

export const RECORDING_SOURCE = 'recording';

export function composeBase(recorded: JnapData, handWritten: SourcedAnswers, corrections: SourcedAnswers): Base {
  const base: Base = {
    data: structuredClone(recorded),
    sources: Object.fromEntries(Object.keys(recorded).map((action) => [action, RECORDING_SOURCE])),
  };
  for (const [action, entry] of Object.entries(handWritten)) {
    if (action in recorded) throw new Error(`${action} is recorded; change it with a correction`);
    addSourced(base, action, entry);
  }
  for (const [action, entry] of Object.entries(corrections)) {
    if (!(action in recorded)) throw new Error(`${action} is not recorded; write it as a hand-written answer`);
    addSourced(base, action, entry);
  }
  return base;
}

function addSourced(base: Base, action: string, { source, answer }: SourcedAnswer): void {
  if (typeof source !== 'string' || source.trim() === '') throw new Error(`${action} names no source`);
  base.data[action] = structuredClone(answer);
  base.sources[action] = source;
}
