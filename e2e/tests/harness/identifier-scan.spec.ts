import { test, expect } from '@playwright/test';
import { renderIdentifierModule, scanIdentifiers, scanPartComponents } from '../../harness/identifier-scan';

const IP_FORM_FIELD = `
  class AppIPFormField extends StatefulWidget {
    const AppIPFormField({super.key, this.identifier, this.header});
    final String? identifier;
    @override
    State<AppIPFormField> createState() => _AppIPFormFieldState();
  }

  class _AppIPFormFieldState extends State<AppIPFormField> {
    Widget _octet(int index) => IdentifierSemantics.textField(
          identifier: partIdentifier(widget.identifier, 'octet-$index'),
          child: TextFormField(),
        );
  }
`;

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

test('a part a component builds with partIdentifier is typed at each call that gives the component its identifier', () => {
  const source = `
    AppIPFormField(
      key: Key('lanIpAddressTextField'),
      identifier: 'local-network-ip-address',
      onChanged: (value) {},
    ),
  `;

  expect(scanIdentifiers(source, scanPartComponents(IP_FORM_FIELD))).toEqual({
    literals: ['local-network-ip-address'],
    patterns: ['local-network-ip-address-octet-${string}'],
  });
});

test('only the identifier the call gives the component itself gets its parts, interpolated or not', () => {
  const source = `
    AppIPFormField(
      header: AppText.bodySmall('IP (v4)', identifier: 'wifi-ip-label'),
      identifier: 'wifi-ip-$band',
    ),
    AppIPFormField(header: AppText(identifier: 'help-text')),
  `;

  expect(scanIdentifiers(source, scanPartComponents(IP_FORM_FIELD))).toEqual({
    literals: ['help-text', 'wifi-ip-label'],
    patterns: ['wifi-ip-${string}', 'wifi-ip-${string}-octet-${string}'],
  });
});

test('a generic component and a call that names its type argument are found too', () => {
  const widget = `
    class AppDropdownButton<T> extends StatefulWidget {}
    class _AppDropdownButtonState<T> extends State<AppDropdownButton<T>> {
      String? _id(T item) => partIdentifier(widget.identifier, 'item-\${itemKey(item)}');
    }
  `;
  const source = `AppDropdownButton<WifiChannelWidth>(identifier: 'wifi-channel-width', items: widths)`;

  expect(scanIdentifiers(source, scanPartComponents(widget)).patterns).toEqual(['wifi-channel-width-item-${string}']);
});

test('a part belongs to the component whose class holds the call, and a state class stands for its widget', () => {
  const source = `
    class AppHelpText extends StatelessWidget {
      // Doesn't build a part: a brace in a comment {
      final label = 'a brace in a string }';
    }
    ${IP_FORM_FIELD}
    class AppNodeCard extends StatelessWidget {
      Widget build(BuildContext context) => Semantics(identifier: partIdentifier(identifier, 'select'));
    }
  `;

  expect(scanPartComponents(source)).toEqual({ AppIPFormField: ['octet-$index'], AppNodeCard: ['select'] });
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
