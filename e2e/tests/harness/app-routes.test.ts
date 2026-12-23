import { test, expect } from '@playwright/test';
import { classifyRequest, type ExternalStub } from '../../harness/app-routes';

const ORIGIN = 'https://router.test';
const BUILD_FILES = new Set(['/index.html', '/main.dart.js', '/assets/canvaskit.wasm']);
const STUBS: ExternalStub[] = [
  { method: 'GET', url: '/cloud/status.json', status: 200, contentType: 'application/json', bodyBase64: '' },
  { method: 'GET', url: 'https://cloud.example.com/geo', status: 200, contentType: 'application/json', bodyBase64: '' },
];

const classify = (method: string, url: string) => classifyRequest(method, url, { origin: ORIGIN, buildFiles: BUILD_FILES, stubs: STUBS });

test('same-origin /JNAP/ goes to the mock', () => {
  expect(classify('POST', `${ORIGIN}/JNAP/`)).toEqual({ kind: 'jnap' });
});

test('a file of the build is served from the build, and / is index.html', () => {
  expect(classify('GET', `${ORIGIN}/main.dart.js`)).toEqual({ kind: 'static', file: '/main.dart.js' });
  expect(classify('GET', `${ORIGIN}/?v=1#/dashboard`)).toEqual({ kind: 'static', file: '/index.html' });
});

test('a recorded same-origin or external call is stubbed', () => {
  expect(classify('GET', `${ORIGIN}/cloud/status.json`)).toEqual({ kind: 'stub', stub: STUBS[0] });
  expect(classify('GET', 'https://cloud.example.com/geo')).toEqual({ kind: 'stub', stub: STUBS[1] });
});

test('a stub matches whatever the order and the encoding of its query', () => {
  const stub: ExternalStub = {
    method: 'GET',
    url: '/cloud/tokens?serialNumber=E2E0000000001&macAddress=02:E2:E0:00:00:01',
    status: 500,
    contentType: 'application/json',
    bodyBase64: '',
  };
  const options = { origin: ORIGIN, buildFiles: BUILD_FILES, stubs: [stub] };
  expect(classifyRequest('GET', `${ORIGIN}/cloud/tokens?macAddress=02%3AE2%3AE0%3A00%3A00%3A01&serialNumber=E2E0000000001`, options)).toEqual({
    kind: 'stub',
    stub,
  });
});

test('anything else is unexpected', () => {
  expect(classify('GET', `${ORIGIN}/jcgi/`)).toEqual({ kind: 'unexpected' });
  expect(classify('POST', `${ORIGIN}/cloud/status.json`)).toEqual({ kind: 'unexpected' });
  expect(classify('GET', 'https://fonts.gstatic.com/s/roboto.woff2')).toEqual({ kind: 'unexpected' });
});
