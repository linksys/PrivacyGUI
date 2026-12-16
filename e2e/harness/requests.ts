const READ_ACTION = /\/(Get|Is|Check)[A-Za-z0-9]*$/;
const FIRMWARE_CHECK = /\/firmwareupdate\/UpdateFirmwareNow\d*$/;

export type SameOriginTarget = { kind: 'jnap' } | { kind: 'build'; file: string } | { kind: 'other' };

export function isReadAction(action: string): boolean {
  return READ_ACTION.test(action);
}

export function isOnlyCheckRequest(request: unknown): boolean {
  return (request as { onlyCheck?: unknown } | null)?.onlyCheck === true;
}

export function isWriteCall(action: string, request: unknown): boolean {
  if (isReadAction(action)) return false;
  return !(FIRMWARE_CHECK.test(action) && isOnlyCheckRequest(request));
}

export function parseJson(text: string | null): { ok: true; value: unknown } | { ok: false } {
  if (text === null || text === '') return { ok: true, value: null };
  try {
    return { ok: true, value: JSON.parse(text) };
  } catch {
    return { ok: false };
  }
}

export function buildFilePath(url: URL): string {
  return url.pathname === '/' ? '/index.html' : url.pathname;
}

export function locateRequest(method: string, url: URL, origin: string, buildFiles: ReadonlySet<string>): SameOriginTarget {
  if (url.origin !== origin) return { kind: 'other' };
  if (url.pathname === '/JNAP/') return { kind: 'jnap' };
  const file = buildFilePath(url);
  if (method === 'GET' && buildFiles.has(file)) return { kind: 'build', file };
  return { kind: 'other' };
}
