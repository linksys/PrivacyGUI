export interface IdentifierScan {
  literals: string[];
  patterns: string[];
}

export type PartComponents = Record<string, string[]>;

const ASSIGNMENT = /\b\w*[iI]dentifier\s*(?::|=(?![=>]))\s*(['"])([^'"\n]*)\1/g;
const KEBAB = /^[a-z0-9][a-z0-9-]*$/;
const KEBAB_PREFIX = /^[a-z0-9][a-z0-9-]*-$/;
const INTERPOLATION = /\$\{[^}]*\}|\$[A-Za-z_]\w*/g;

const CLASS_DECLARATION = /\bclass\s+(\w+)(?:<[^{]*?>)?\s+extends\s+(\w+)(?:<(\w+))?[^{]*\{/g;
const PART_CALL = /\bpartIdentifier\(\s*[\w.]+\s*,\s*(['"])([^'"\n]*)\1\s*\)/g;
const OWN_IDENTIFIER = /(?<![\w.])identifier\s*:\s*(['"])([^'"\n]*)\1/g;
const OPENING = '([{';
const CLOSING = ')]}';

function stringEnd(source: string, start: number): number {
  const raw = source[start] === 'r';
  const open = raw ? start + 1 : start;
  const quote = source.startsWith(source[open].repeat(3), open) ? source[open].repeat(3) : source[open];
  for (let i = open + quote.length; i < source.length; i++) {
    if (!raw && source[i] === '\\') i++;
    else if (!raw && source.startsWith('${', i)) i = bracketEnd(source, i + 1);
    else if (source.startsWith(quote, i)) return i + quote.length;
  }
  return source.length;
}

function skipNonCode(source: string, i: number): number | null {
  if (source.startsWith('//', i)) {
    const end = source.indexOf('\n', i);
    return end < 0 ? source.length : end;
  }
  if (source.startsWith('/*', i)) {
    const end = source.indexOf('*/', i + 2);
    return end < 0 ? source.length : end + 2;
  }
  const quoteAt = source[i] === 'r' && !/\w/.test(source[i - 1] ?? '') ? i + 1 : i;
  if (source[quoteAt] === "'" || source[quoteAt] === '"') return stringEnd(source, i);
  return null;
}

function bracketEnd(source: string, open: number): number {
  let depth = 0;
  for (let i = open; i < source.length; ) {
    const skipped = skipNonCode(source, i);
    if (skipped !== null) {
      i = skipped;
      continue;
    }
    if (OPENING.includes(source[i])) depth++;
    else if (CLOSING.includes(source[i]) && --depth === 0) return i;
    i++;
  }
  return source.length;
}

function topLevelArguments(source: string, open: number): string {
  const close = bracketEnd(source, open);
  let text = '';
  let depth = 0;
  for (let i = open + 1; i < close; ) {
    const skipped = skipNonCode(source, i);
    if (skipped !== null) {
      if (depth === 0) text += source.slice(i, skipped);
      i = skipped;
      continue;
    }
    if (OPENING.includes(source[i])) depth++;
    if (depth === 0) text += source[i];
    if (CLOSING.includes(source[i])) depth--;
    i++;
  }
  return text;
}

function typedForm(value: string): string {
  return value.replace(INTERPOLATION, '${string}').replace(/(\$\{string\})+/g, '${string}');
}

function typedIdentifier(value: string): string | null {
  const firstInterpolation = value.indexOf('$');
  if (firstInterpolation < 0) return KEBAB.test(value) ? value : null;
  return KEBAB_PREFIX.test(value.slice(0, firstInterpolation)) ? typedForm(value) : null;
}

export function scanPartComponents(source: string): PartComponents {
  const components: PartComponents = {};
  for (const declaration of source.matchAll(CLASS_DECLARATION)) {
    const [, name, superclass, typeArgument] = declaration;
    const component = superclass.endsWith('State') && typeArgument ? typeArgument : name;
    const open = declaration.index! + declaration[0].length - 1;
    const body = source.slice(open, bracketEnd(source, open));
    for (const call of body.matchAll(PART_CALL)) {
      (components[component] ??= []).push(call[2]);
    }
  }
  return components;
}

export function scanIdentifiers(source: string, parts: PartComponents = {}): IdentifierScan {
  const literals = new Set<string>();
  const patterns = new Set<string>();
  const add = (value: string | null) => {
    if (value === null) return;
    (value.includes('${string}') ? patterns : literals).add(value);
  };
  for (const match of source.matchAll(ASSIGNMENT)) add(typedIdentifier(match[2]));
  for (const [component, names] of Object.entries(parts)) {
    for (const call of source.matchAll(new RegExp(`\\b${component}(?:<[^()]*?>)?(?:\\.\\w+)?\\(`, 'g'))) {
      const args = topLevelArguments(source, call.index! + call[0].length - 1);
      for (const match of args.matchAll(OWN_IDENTIFIER)) {
        const identifier = typedIdentifier(match[2]);
        if (identifier === null) continue;
        for (const name of names) add(typedForm(`${identifier}-${name}`));
      }
    }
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
