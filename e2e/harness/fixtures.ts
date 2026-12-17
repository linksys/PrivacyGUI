import { test as base } from '@playwright/test';
import { assertNoViolations, installAppRoutes, type AppRoutes, type ExternalStub } from './app-routes';
import { JnapMock, type JnapData } from './jnap-mock';
import { defaultSetRules } from './set-rules';

export const APP_ORIGIN = 'https://router.test';
export const MOCK_ADMIN_PASSWORD = 'E2e-Admin-1234';

export interface AppTestOptions {
  buildDir: string;
  data: JnapData;
  stubs: readonly ExternalStub[];
}

export interface AppFixtures {
  mock: JnapMock;
  appRoutes: AppRoutes;
}

export function createAppTest(options: AppTestOptions) {
  return base.extend<AppFixtures>({
    mock: async ({}, use) => {
      await use(new JnapMock({ data: options.data, setRules: defaultSetRules, adminPassword: MOCK_ADMIN_PASSWORD }));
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
  });
}
