import { test as base, type Page } from '@playwright/test';
import { assertNoViolations, installAppRoutes, type AppRoutes, type ExternalStub } from './app-routes';
import { JnapMock, type JnapData } from './jnap-mock';
import { applyScenarios, type ScenarioName } from './scenarios';
import { defaultSetRules, defaultSideEffects } from './set-rules';

export const APP_ORIGIN = 'https://router.test';
export const MOCK_ADMIN_PASSWORD = 'E2e-Admin-1234';
export const KNOWN_PAGE_ERRORS: readonly KnownPageError[] = [];

export interface KnownPageError {
  pattern: RegExp;
  cause: string;
}

export interface AppTestOptions {
  buildDir: string;
  data: JnapData;
  stubs: readonly ExternalStub[];
}

export interface PageLog {
  readonly errors: string[];
  readonly console: string[];
}

export interface AppFixtures {
  scenarios: ScenarioName[];
  mock: JnapMock;
  appRoutes: AppRoutes;
  pageLog: PageLog;
}

export function createAppTest(options: AppTestOptions) {
  return base.extend<AppFixtures>({
    scenarios: [[], { option: true }],
    mock: async ({ scenarios }, use) => {
      const start = applyScenarios(options.data, scenarios);
      await use(
        new JnapMock({
          data: start.data,
          setRules: defaultSetRules,
          sideEffects: defaultSideEffects,
          adminPassword: start.adminPassword ?? MOCK_ADMIN_PASSWORD,
        }),
      );
    },
    appRoutes: [
      async ({ context, mock }, use) => {
        const routes = await installAppRoutes(context, {
          origin: APP_ORIGIN,
          buildDir: options.buildDir,
          mock,
          stubs: options.stubs,
        });
        await use(routes);
        assertNoViolations(routes.violations, mock.violations);
      },
      { auto: true },
    ],
    pageLog: [
      async ({ context }, use, testInfo) => {
        const log: PageLog = { errors: [], console: [] };
        const watch = (page: Page) => {
          page.on('pageerror', (error) => log.errors.push(error.message.split('\n')[0]));
          page.on('console', (message) => log.console.push(`[${message.type()}] ${message.text()}`));
        };
        context.pages().forEach(watch);
        context.on('page', watch);
        await use(log);
        const unexpected = log.errors.filter((error) => !KNOWN_PAGE_ERRORS.some((known) => known.pattern.test(error)));
        if ((testInfo.status !== 'passed' || unexpected.length > 0) && log.console.length > 0) {
          await testInfo.attach('console', { body: log.console.join('\n'), contentType: 'text/plain' });
        }
        if (unexpected.length > 0) {
          throw new Error(`The page threw:\n${unexpected.map((error) => `  - ${error}`).join('\n')}`);
        }
      },
      { auto: true },
    ],
  });
}
