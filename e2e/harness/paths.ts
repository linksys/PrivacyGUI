import * as path from 'path';

const E2E_DIR = path.resolve(__dirname, '..');
export const APP_DIR = path.resolve(process.env.APP_DIR ?? path.join(E2E_DIR, '..'));
export const BUILD_DIR = path.join(APP_DIR, 'build', 'web');
export const DATA_DIR = path.join(E2E_DIR, 'data');
export const JNAP_DATA_FILE = path.join(DATA_DIR, 'jnap.json');
export const STUBS_FILE = path.join(DATA_DIR, 'stubs.json');
export const LOCAL_DIR = path.join(E2E_DIR, '.local');
export const SENSITIVE_HASHES_FILE = path.join(LOCAL_DIR, 'sensitive.sha256');
