const READ_ACTION = /\/(Get|Is|Check)[A-Za-z0-9]*$/;
const WRITE_ACTION = /\/Set[A-Za-z0-9]*$/;

export type SameOriginTarget = { kind: 'jnap' } | { kind: 'build'; file: string } | { kind: 'other' };

export function isReadAction(action: string): boolean {
  return READ_ACTION.test(action);
}

export function isWriteAction(action: string): boolean {
  return WRITE_ACTION.test(action);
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
