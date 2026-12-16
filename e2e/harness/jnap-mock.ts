export interface JnapResponse {
  result: string;
  output?: Record<string, unknown>;
  responses?: JnapResponse[];
  error?: string;
}

export type JnapData = Record<string, JnapResponse>;

export interface JnapCall {
  action: string;
  request: unknown;
}

export const TRANSACTION_ACTION = 'http://linksys.com/jnap/core/Transaction';

const ACTION_PREFIX = 'http://linksys.com/jnap/';

export interface JnapStore {
  updateOutputs(baseName: string, update: (output: Record<string, unknown>) => void): void;
  violation(message: string): void;
}

export type SetRule = (store: JnapStore, request: unknown) => void;

export interface JnapMockOptions {
  data: JnapData;
  setRules?: Record<string, SetRule>;
  adminPassword: string;
}

export function actionBaseName(action: string): string {
  return action.replace(ACTION_PREFIX, '').replace(/\d+$/, '');
}

export class JnapMock {
  readonly calls: JnapCall[] = [];
  readonly violations: string[] = [];
  private readonly recorded: JnapData;
  private data: JnapData;
  private readonly setRules: Record<string, SetRule>;
  private readonly adminPassword: string;
  private readonly store: JnapStore = {
    updateOutputs: (baseName, update) => {
      for (const [action, response] of Object.entries(this.data)) {
        if (actionBaseName(action) === baseName && response.output) update(response.output);
      }
    },
    violation: (message) => {
      this.violations.push(message);
    },
  };

  constructor(options: JnapMockOptions) {
    this.recorded = structuredClone(options.data);
    this.data = structuredClone(options.data);
    this.setRules = options.setRules ?? {};
    this.adminPassword = options.adminPassword;
  }

  seed(overrides: JnapData): void {
    Object.assign(this.data, structuredClone(overrides));
  }

  reset(): void {
    this.data = structuredClone(this.recorded);
    this.calls.length = 0;
    this.violations.length = 0;
  }

  handle(action: string, request: unknown, headers: Record<string, string>): JnapResponse {
    this.calls.push({ action, request: structuredClone(request) });
    if (!this.isAuthorized(headers)) {
      return { result: '_ErrorUnauthorized' };
    }
    if (action === TRANSACTION_ACTION) {
      return this.handleTransaction(request as JnapCall[]);
    }
    return this.handleSingle(action, request);
  }

  private isAuthorized(headers: Record<string, string>): boolean {
    const entry = Object.entries(headers).find(([name]) => name.toLowerCase() === 'x-jnap-authorization');
    if (!entry) return true;
    return entry[1] === `Basic ${Buffer.from(`admin:${this.adminPassword}`).toString('base64')}`;
  }

  private handleTransaction(items: JnapCall[]): JnapResponse {
    const responses: JnapResponse[] = [];
    for (const item of items) {
      const response = this.handleSingle(item.action, item.request);
      responses.push(response);
      if (response.result !== 'OK') {
        return { result: response.result, responses };
      }
    }
    return { result: 'OK', responses };
  }

  private handleSingle(action: string, request: unknown): JnapResponse {
    const rule = this.setRules[actionBaseName(action)];
    if (rule) {
      try {
        rule(this.store, request);
      } catch (error) {
        this.violations.push(`JNAP mock rule for ${action} threw: ${(error as Error).message}`);
        return { result: '_ErrorMockRule' };
      }
      return { result: 'OK', output: {} };
    }
    const recorded = this.data[action];
    if (!recorded) {
      this.violations.push(`JNAP mock has no data or rule for ${action}`);
      return { result: '_ErrorUnknownAction' };
    }
    return structuredClone(recorded);
  }
}
