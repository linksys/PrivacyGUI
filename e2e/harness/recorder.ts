import type { BrowserContext, Request, Route } from '@playwright/test';
import { fulfillStatic, listBuildFiles } from './app-routes';
import { TRANSACTION_ACTION, type JnapCall, type JnapResponse } from './jnap-mock';
import { buildFilePath, isReadAction, locateRequest, parseJson } from './requests';
import { isSecretKey } from './sanitize';

const BLOCKED_RESULT = '_ErrorBlockedByRecorder';
const FORWARDED_SAME_ORIGIN = /^\/(assets|cloud)\//;

export type RecordingDecision = 'static' | 'forward-jnap' | 'forward-http' | 'block';

export type CaptureEntry =
  | { kind: 'jnap'; action: string; request: unknown; response: JnapResponse }
  | { kind: 'http'; method: string; url: string; status: number; contentType: string; bodyBase64: string }
  | { kind: 'blocked'; method: string; url: string; action?: string }
  | { kind: 'failed'; method: string; url: string; action?: string; error: string };

export interface UpstreamResponse {
  status: number;
  contentType: string;
  body: Buffer;
}

export type Upstream = (request: Request, route: Route) => Promise<UpstreamResponse>;

export interface RecordingRoutesOptions {
  origin: string;
  buildDir: string;
  upstream: Upstream;
  capture: (entry: CaptureEntry) => void;
}

export const fetchFromRouter: Upstream = async (_request, route) => {
  const response = await route.fetch();
  return {
    status: response.status(),
    contentType: response.headers()['content-type'] ?? 'application/octet-stream',
    body: await response.body(),
  };
};

export interface RecordingOptions {
  origin: string;
  buildFiles: ReadonlySet<string>;
}

export function recordingDecision(
  method: string,
  rawUrl: string,
  action: string,
  body: unknown,
  options: RecordingOptions,
): RecordingDecision {
  const located = locateRequest(method, new URL(rawUrl), options.origin, options.buildFiles);
  if (located.kind === 'jnap') {
    if (action === TRANSACTION_ACTION) {
      const items = Array.isArray(body) ? (body as JnapCall[]) : [];
      return items.length > 0 && items.every((item) => isReadAction(item.action)) ? 'forward-jnap' : 'block';
    }
    return isReadAction(action) ? 'forward-jnap' : 'block';
  }
  if (located.kind === 'build') return 'static';
  if (method !== 'GET') return 'block';
  const url = new URL(rawUrl);
  if (url.origin === options.origin && !FORWARDED_SAME_ORIGIN.test(url.pathname)) return 'block';
  return 'forward-http';
}

function redactSecrets(value: unknown, secret = false): unknown {
  if ((typeof value === 'string' || typeof value === 'number') && secret) return '<redacted>';
  if (Array.isArray(value)) return value.map((item) => redactSecrets(item, secret));
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, redactSecrets(item, secret || isSecretKey(key))]));
  }
  return value;
}

export async function installRecordingRoutes(context: BrowserContext, options: RecordingRoutesOptions): Promise<void> {
  const decisionOptions: RecordingOptions = { origin: options.origin, buildFiles: listBuildFiles(options.buildDir) };

  const answer = async (route: Route) => {
    const request = route.request();
    const method = request.method();
    const action = (await request.allHeaders())['x-jnap-action'] ?? '';
    const parsed = parseJson(request.postData());
    const body = parsed.ok ? parsed.value : undefined;
    const decision = recordingDecision(method, request.url(), action, body, decisionOptions);
    let upstream: UpstreamResponse | undefined;
    if (decision === 'forward-jnap' || decision === 'forward-http') {
      try {
        upstream = await options.upstream(request, route);
      } catch (error) {
        const message = (error as Error).message.split('\n')[0];
        options.capture({ kind: 'failed', method, url: request.url(), ...(action ? { action } : {}), error: message });
        await route.abort('failed');
        return;
      }
    }
    switch (decision) {
      case 'static':
        await fulfillStatic(route, options.buildDir, buildFilePath(new URL(request.url())));
        return;
      case 'forward-jnap': {
        if (!upstream) return;
        const response = parseJson(upstream.body.toString('utf8'));
        if (response.ok && response.value && typeof response.value === 'object') {
          options.capture({ kind: 'jnap', action, request: redactSecrets(body), response: response.value as JnapResponse });
        } else {
          options.capture({ kind: 'failed', method, url: request.url(), action, error: `the router answered ${upstream.status} with a body that is not JSON` });
        }
        await route.fulfill({ status: upstream.status, contentType: upstream.contentType, body: upstream.body });
        return;
      }
      case 'forward-http': {
        if (!upstream) return;
        const url = new URL(request.url());
        options.capture({
          kind: 'http',
          method,
          url: url.origin === options.origin ? `${url.pathname}${url.search}` : request.url(),
          status: upstream.status,
          contentType: upstream.contentType,
          bodyBase64: upstream.body.toString('base64'),
        });
        await route.fulfill({ status: upstream.status, contentType: upstream.contentType, body: upstream.body });
        return;
      }
      case 'block':
        options.capture({ kind: 'blocked', method, url: request.url(), ...(action ? { action } : {}) });
        if (action) {
          await route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify({ result: BLOCKED_RESULT }) });
        } else {
          await route.abort('blockedbyclient');
        }
        return;
    }
  };

  await context.route('**/*', async (route) => {
    try {
      await answer(route);
    } catch (error) {
      const request = route.request();
      options.capture({ kind: 'failed', method: request.method(), url: request.url(), error: (error as Error).message.split('\n')[0] });
      await route.abort('failed').catch(() => {});
    }
  });
}
