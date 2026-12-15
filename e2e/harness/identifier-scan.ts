export interface IdentifierScan {
  literals: string[];
  patterns: string[];
}

const ASSIGNMENT = /\b\w*[iI]dentifier\s*(?::|=(?![=>]))\s*(['"])([^'"\n]*)\1/g;
const KEBAB = /^[a-z0-9][a-z0-9-]*$/;
const KEBAB_PREFIX = /^[a-z0-9][a-z0-9-]*-$/;
const INTERPOLATION = /\$\{[^}]*\}|\$[A-Za-z_]\w*/g;

export function scanIdentifiers(source: string): IdentifierScan {
  const literals = new Set<string>();
  const patterns = new Set<string>();
  for (const match of source.matchAll(ASSIGNMENT)) {
    const value = match[2];
    const firstInterpolation = value.indexOf('$');
    if (firstInterpolation < 0) {
      if (KEBAB.test(value)) literals.add(value);
      continue;
    }
    if (!KEBAB_PREFIX.test(value.slice(0, firstInterpolation))) continue;
    patterns.add(value.replace(INTERPOLATION, '${string}').replace(/(\$\{string\})+/g, '${string}'));
  }
  return { literals: [...literals].sort(), patterns: [...patterns].sort() };
}

export function mergeScans(scans: IdentifierScan[]): IdentifierScan {
  return {
    literals: [...new Set(scans.flatMap((s) => s.literals))].sort(),
    patterns: [...new Set(scans.flatMap((s) => s.patterns))].sort(),
  };
}

export function renderIdentifierModule(scan: IdentifierScan): string {
  const patternType = scan.patterns.length > 0 ? scan.patterns.map((p) => `\`${p}\``).join(' | ') : 'never';
  return [
    'export const IDS = [',
    ...scan.literals.map((id) => `  '${id}',`),
    '] as const;',
    '',
    'export type Id = (typeof IDS)[number];',
    '',
    `export type PatternId = ${patternType};`,
    '',
  ].join('\n');
}
