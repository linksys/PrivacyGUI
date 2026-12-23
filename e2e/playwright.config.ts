import { defineConfig, type Project } from '@playwright/test';

const APP_USE: Project['use'] = {
  viewport: { width: 1280, height: 800 },
  actionTimeout: 45_000,
  navigationTimeout: 45_000,
  trace: 'retain-on-failure',
  screenshot: 'only-on-failure',
};

export default defineConfig({
  testDir: './tests',
  fullyParallel: true,
  forbidOnly: true,
  retries: 0,
  workers: 2,
  timeout: 120_000,
  expect: { timeout: 30_000 },
  reporter: [['list'], ['html', { open: 'never' }]],
  use: {
    channel: 'chrome',
    headless: true,
    serviceWorkers: 'block',
  },
  projects: [
    {
      name: 'harness',
      testDir: './tests/harness',
    },
    {
      name: 'pages',
      testDir: './tests/pages',
      use: APP_USE,
    },
    {
      name: 'flows',
      testDir: './tests/flows',
      use: APP_USE,
    },
  ],
});
