import * as fs from 'fs';
import * as path from 'path';
import type { BrowserContext, Route } from '@playwright/test';
import type { JnapMock } from './jnap-mock';
import { locateRequest, parseJson } from './requests';

const CONTENT_TYPES: Record<string, string> = {
  '.html': 'text/html',
  '.js': 'text/javascript',
  '.mjs': 'text/javascript',
  '.json': 'application/json',
  '.wasm': 'application/wasm',
  '.css': 'text/css',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.webp': 'image/webp',
  '.otf': 'font/otf',
  '.ttf': 'font/ttf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.txt': 'text/plain',
};

export interface ExternalStub {
  method: string;
  url: string;
  status: number;
  contentType: string;
  bodyBase64: string;
}

export type RouteTarget =
  | { kind: 'jnap' }
  | { kind: 'static'; file: string }
  | { kind: 'stub'; stub: ExternalStub }
  | { kind: 'unexpected' };

export interface ClassifyOptions {
  origin: string;
  buildFiles: ReadonlySet<string>;
  stubs: readonly ExternalStub[];
}

function stubKey(rawUrl: string, origin: string): string {
  const url = new URL(rawUrl, origin);
  const params = [...url.searchParams.entries()].sort(([a, av], [b, bv]) => a.localeCompare(b) || av.localeCompare(bv));
  const query = new URLSearchParams(params).toString();
  const base = url.origin === origin ? url.pathname : `${url.origin}${url.pathname}`;
  return query ? `${base}?${query}` : base;
}

export function classifyRequest(method: string, rawUrl: string, options: ClassifyOptions): RouteTarget {
  const located = locateRequest(method, new URL(rawUrl), options.origin, options.buildFiles);
  if (located.kind === 'jnap') return { kind: 'jnap' };
  if (located.kind === 'build') return { kind: 'static', file: located.file };
  const key = stubKey(rawUrl, options.origin);
  const stub = options.stubs.find((s) => s.method === method && stubKey(s.url, options.origin) === key);
  if (stub) return { kind: 'stub', stub };
  return { kind: 'unexpected' };
}

export interface AppRoutes {
  readonly origin: string;
  readonly violations: string[];
  readonly navigations: string[];
  expectNavigation(url: string): void;
}

export interface AppRoutesOptions {
  origin: string;
  buildDir: string;
  mock: JnapMock;
  stubs: readonly ExternalStub[];
}

export function listBuildFiles(buildDir: string): Set<string> {
  const files = new Set<string>();
  const walk = (dir: string) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else files.add(`/${path.relative(buildDir, full).split(path.sep).join('/')}`);
    }
  };
  walk(buildDir);
  return files;
}

export async function fulfillStatic(route: Route, buildDir: string, file: string): Promise<void> {
  const full = path.join(buildDir, file);
  await route.fulfill({
    status: 200,
    contentType: CONTENT_TYPES[path.extname(full)] ?? 'application/octet-stream',
    body: fs.readFileSync(full),
  });
}

export async function installAppRoutes(context: BrowserContext, options: AppRoutesOptions): Promise<AppRoutes> {
  const violations: string[] = [];
  const navigations: string[] = [];
  const expectedNavigations = new Set<string>();
  const classifyOptions: ClassifyOptions = {
    origin: options.origin,
    buildFiles: listBuildFiles(options.buildDir),
    stubs: options.stubs,
  };

  const answer = async (route: Route) => {
    const request = route.request();
    if (request.isNavigationRequest() && expectedNavigations.has(request.url())) {
      navigations.push(request.url());
      // An aborted navigation shows no error page, so the page stays where it is.
      await route.abort('aborted');
      return;
    }
    const target = classifyRequest(request.method(), request.url(), classifyOptions);
    switch (target.kind) {
      case 'jnap': {
        if (options.mock.unreachable) {
          await route.abort('connectionrefused');
          return;
        }
        const headers = await request.allHeaders();
        const action = headers['x-jnap-action'] ?? '';
        const body = parseJson(request.postData());
        if (!body.ok) {
          violations.push(`JNAP request body is not JSON: ${action}`);
          await route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify({ result: '_ErrorMockInvalidRequest' }) });
          return;
        }
        const response = options.mock.handle(action, body.value ?? {}, headers);
        await route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify(response) });
        return;
      }
      case 'static':
        await fulfillStatic(route, options.buildDir, target.file);
        return;
      case 'stub':
        await route.fulfill({
          status: target.stub.status,
          contentType: target.stub.contentType,
          body: Buffer.from(target.stub.bodyBase64, 'base64'),
        });
        return;
      case 'unexpected':
        violations.push(`Unexpected request: ${request.method()} ${request.url()}`);
        await route.abort('blockedbyclient');
        return;
    }
  };

  await context.route('**/*', async (route: Route) => {
    try {
      await answer(route);
    } catch (error) {
      violations.push(`The route failed for ${route.request().method()} ${route.request().url()}: ${(error as Error).message}`);
      await route.abort('failed').catch(() => {});
    }
  });

  return {
    origin: options.origin,
    violations,
    navigations,
    expectNavigation: (url) => {
      expectedNavigations.add(new URL(url).href);
    },
  };
}

export function assertNoViolations(...lists: readonly string[][]): void {
  const all = lists.flat();
  if (all.length > 0) {
    throw new Error(`The app went outside the mock:\n${all.map((v) => `  - ${v}`).join('\n')}`);
  }
}
