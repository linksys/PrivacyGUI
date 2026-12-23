import type { SourcedAnswers } from './compose';
import { ddnsAnswers } from './ddns';
import { firewallAnswers } from './firewall';
import { routerAnswers } from './router';

export const handWritten: SourcedAnswers = { ...routerAnswers, ...ddnsAnswers, ...firewallAnswers };

export const corrections: SourcedAnswers = {};
