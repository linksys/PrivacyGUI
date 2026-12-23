import * as fs from 'fs';
import type { JnapData } from '../jnap-mock';
import { JNAP_DATA_FILE } from '../paths';
import { corrections, handWritten } from './answers';
import { composeBase } from './compose';

export const suiteBase = composeBase(readRecording(), handWritten, corrections);

function readRecording(): JnapData {
  if (!fs.existsSync(JNAP_DATA_FILE)) throw new Error(`${JNAP_DATA_FILE} is missing; see the recording section of README.md`);
  return JSON.parse(fs.readFileSync(JNAP_DATA_FILE, 'utf8')) as JnapData;
}
