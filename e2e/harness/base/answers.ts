import type { SourcedAnswers } from './compose';
import { ddnsAnswers } from './ddns';
import { firewallAnswers } from './firewall';
import { routerAnswers } from './router';
import { setupAnswers } from './setup';

export const handWritten: SourcedAnswers = { ...routerAnswers, ...ddnsAnswers, ...firewallAnswers, ...setupAnswers };

export const corrections: SourcedAnswers = {};
