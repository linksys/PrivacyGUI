export interface JnapResponse {
  result: string;
  output?: Record<string, unknown>;
  responses?: JnapResponse[];
  error?: string;
  sideEffects?: string[];
}

export type JnapData = Record<string, JnapResponse>;

export interface JnapCall {
  action: string;
  request: unknown;
}

export const TRANSACTION_ACTION = 'http://linksys.com/jnap/core/Transaction';

const ACTION_PREFIX = 'http://linksys.com/jnap/';
const NO_AUTH_ACTIONS: ReadonlySet<string> = new Set(
  [
    'core/GetDeviceInfo',
    'core/IsAdminPasswordDefault',
    'core/CheckAdminPassword3',
    'core/GetAdminPasswordAuthStatus',
    'core/GetAdminPasswordHint',
    'core/GetUnsecuredWiFiWarning',
    'core/SetUnsecuredWiFiWarning',
    'core/IsServiceSupported',
    'router/GetWANStatus',
    'router/GetWANStatus3',
    'nodes/smartmode/GetDeviceMode',
    'nodes/setup/SetAdminPassword',
    'nodes/setup/SetAdminPassword2',
    'nodes/setup/VerifyRouterResetCode',
    'nodes/setup/IsAdminPasswordSetByUser',
    'nodes/setup/GetAutoConfigurationSettings',
    'nodes/setup/SetUserAcknowledgedAutoConfiguration',
    'nodes/setup/GetAutoMasterStatus',
  ].map((name) => `${ACTION_PREFIX}${name}`),
);
const PASSWORD_CHECK = /\/core\/CheckAdminPassword\d*$/;
const FIRST_PASSWORD_FAILURE = { attemptsRemaining: 4, delayTimeRemaining: 5 };

export interface JnapStore {
  readOutput(baseName: string): Record<string, unknown> | undefined;
  updateOutputs(baseName: string, update: (output: Record<string, unknown>) => void): void;
  setAdminPassword(password: string): void;
  moveAway(): void;
  violation(message: string): void;
}

export type SetRule = (store: JnapStore, request: unknown) => Record<string, unknown> | void;

export interface SideEffectRule {
  source: string;
  sideEffects: (store: JnapStore, request: unknown) => string[];
}

export interface JnapMockOptions {
  data: JnapData;
  setRules?: Record<string, SetRule>;
  sideEffects?: Record<string, SideEffectRule>;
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
  private readonly seeded = new Set<string>();
  private readonly setRules: Record<string, SetRule>;
  private readonly sideEffects: Record<string, SideEffectRule>;
  private readonly initialAdminPassword: string;
  private adminPassword: string;
  private ruleAction = '';
  private moved = false;
  private readonly store: JnapStore = {
    readOutput: (baseName) => {
      const entry = Object.entries(this.data).find(([action, response]) => actionBaseName(action) === baseName && response.output);
      return entry ? structuredClone(entry[1].output) : undefined;
    },
    updateOutputs: (baseName, update) => {
      const reads = Object.entries(this.data).filter(([action, response]) => actionBaseName(action) === baseName && response.output);
      if (reads.length === 0) {
        this.violations.push(`JNAP mock rule for ${this.ruleAction} changes ${baseName}, which the data does not hold`);
        return;
      }
      for (const [, response] of reads) update(response.output!);
    },
    setAdminPassword: (password) => this.setAdminPassword(password),
    moveAway: () => this.moveAway(),
    violation: (message) => {
      this.violations.push(message);
    },
  };

  constructor(options: JnapMockOptions) {
    this.recorded = structuredClone(options.data);
    this.data = structuredClone(options.data);
    this.setRules = options.setRules ?? {};
    this.sideEffects = options.sideEffects ?? {};
    this.initialAdminPassword = options.adminPassword;
    this.adminPassword = options.adminPassword;
  }

  get unreachable(): boolean {
    return this.moved;
  }

  setAdminPassword(password: string): void {
    this.adminPassword = password;
  }

  moveAway(): void {
    this.moved = true;
  }

  seed(overrides: JnapData): void {
    Object.assign(this.data, structuredClone(overrides));
    for (const action of Object.keys(overrides)) this.seeded.add(action);
  }

  reset(): void {
    this.data = structuredClone(this.recorded);
    this.adminPassword = this.initialAdminPassword;
    this.moved = false;
    this.seeded.clear();
    this.calls.length = 0;
    this.violations.length = 0;
  }

  handle(action: string, request: unknown, headers: Record<string, string>): JnapResponse {
    this.calls.push({ action, request: structuredClone(request) });
    const authorized = this.carriesAdminPassword(headers);
    if (action === TRANSACTION_ACTION) {
      return this.handleTransaction(request as JnapCall[], authorized);
    }
    return this.handleSingle(action, request, authorized);
  }

  private carriesAdminPassword(headers: Record<string, string>): boolean {
    const entry = Object.entries(headers).find(([name]) => name.toLowerCase() === 'x-jnap-authorization');
    return entry?.[1] === `Basic ${Buffer.from(`admin:${this.adminPassword}`).toString('base64')}`;
  }

  private handleTransaction(items: JnapCall[], authorized: boolean): JnapResponse {
    const responses: JnapResponse[] = [];
    const sideEffects = new Set<string>();
    for (const item of items) {
      const { sideEffects: itemSideEffects = [], ...response } = this.handleSingle(item.action, item.request, authorized);
      responses.push(response);
      if (response.result !== 'OK') {
        return { result: response.result, responses };
      }
      for (const sideEffect of itemSideEffects) sideEffects.add(sideEffect);
    }
    return sideEffects.size > 0 ? { result: 'OK', responses, sideEffects: [...sideEffects] } : { result: 'OK', responses };
  }

  private handleSingle(action: string, request: unknown, authorized: boolean): JnapResponse {
    const rule = this.setRules[actionBaseName(action)];
    const recorded = this.data[action];
    const passwordCheck = PASSWORD_CHECK.test(action);
    if (!rule && !recorded && !passwordCheck) {
      this.violations.push(`JNAP mock has no data or rule for ${action}`);
      return { result: '_ErrorUnknownAction' };
    }
    if (!authorized && !NO_AUTH_ACTIONS.has(action)) {
      return { result: '_ErrorUnauthorized' };
    }
    if (this.seeded.has(action)) {
      return structuredClone(recorded);
    }
    if (passwordCheck) {
      const candidate = (request as { adminPassword?: unknown } | null)?.adminPassword;
      const valid = candidate === undefined ? authorized : candidate === this.adminPassword;
      return valid
        ? { result: 'OK', output: { isPasswordValid: true } }
        : { result: 'ErrorInvalidAdminPassword', output: { ...FIRST_PASSWORD_FAILURE } };
    }
    if (rule) {
      this.ruleAction = action;
      try {
        const sideEffects = this.sideEffects[actionBaseName(action)]?.sideEffects(this.store, request) ?? [];
        const violations = this.violations.length;
        const output = rule(this.store, request);
        const answer: JnapResponse = { result: 'OK', output: structuredClone(output ?? {}) };
        return sideEffects.length > 0 && this.violations.length === violations ? { ...answer, sideEffects } : answer;
      } catch (error) {
        this.violations.push(`JNAP mock rule for ${action} threw: ${(error as Error).message}`);
        return { result: '_ErrorMockRule' };
      }
    }
    return structuredClone(recorded);
  }
}
