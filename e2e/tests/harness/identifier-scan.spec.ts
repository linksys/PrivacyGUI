import { test, expect } from '@playwright/test';
import { renderIdentifierModule, scanIdentifiers } from '../../harness/identifier-scan';

test('a literal identifier is found, in single or double quotes', () => {
  const source = `
    AppTextField(identifier: 'wifi-simple-name', onChanged: (_) {}),
    AppFilledButton(identifier:
        "login-submit"),
  `;
  expect(scanIdentifiers(source)).toEqual({ literals: ['login-submit', 'wifi-simple-name'], patterns: [] });
});

test('a default value of an identifier parameter is found', () => {
  const source = `this.positiveIdentifier = 'page-save', this.negativeIdentifier = 'page-cancel',`;
  expect(scanIdentifiers(source).literals).toEqual(['page-cancel', 'page-save']);
});

test('an interpolated identifier with a literal prefix becomes a pattern', () => {
  const source = `
    identifier: 'nav-\${type.identifierKey}',
    identifier: 'auto-ipoe-field-$field',
  `;
  expect(scanIdentifiers(source)).toEqual({ literals: [], patterns: ['auto-ipoe-field-${string}', 'nav-${string}'] });
});

test('an identifier with no literal prefix, or not a literal at all, is left out', () => {
  const source = `
    identifier: '\${widget.identifier}-add',
    identifier: widget.identifier,
    identifier: _rowIdentifier('edit'),
  `;
  expect(scanIdentifiers(source)).toEqual({ literals: [], patterns: [] });
});

test('the generated module types literals and patterns apart', () => {
  expect(renderIdentifierModule({ literals: ['login-submit', 'page-save'], patterns: ['nav-${string}', 'wifi-${string}'] })).toBe(
    [
      'export const IDS = [',
      "  'login-submit',",
      "  'page-save',",
      '] as const;',
      '',
      'export type Id = (typeof IDS)[number];',
      '',
      'export type PatternId = `nav-${string}` | `wifi-${string}`;',
      '',
    ].join('\n'),
  );
  expect(renderIdentifierModule({ literals: ['page-save'], patterns: [] })).toContain('export type PatternId = never;');
});
