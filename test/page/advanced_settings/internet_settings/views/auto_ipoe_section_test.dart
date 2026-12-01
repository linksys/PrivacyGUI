import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/advanced_settings/internet_settings/views/auto_ipoe_section.dart';
import 'package:privacy_gui/page/auto_ipoe/models/auto_ipoe_models.dart';

import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_widget.dart';

/// Every mode the dropdown can offer: all but disabled.
const _modes = [
  AutoIPoEMode.auto,
  AutoIPoEMode.biglobeStaticIp,
  AutoIPoEMode.standardIpip,
  AutoIPoEMode.v6PlusStaticIp,
  AutoIPoEMode.ocnVirtualConnectStaticIp,
  AutoIPoEMode.transixStaticIp,
  AutoIPoEMode.asahiNetStaticIp,
  AutoIPoEMode.xpassStaticIp,
  AutoIPoEMode.ocxHikariV6ixStaticIp,
];

/// The fields each mode's editor shows. A mode left out shows none.
const _fieldsByMode = {
  AutoIPoEMode.biglobeStaticIp: ['biglobe-user-id', 'biglobe-password'],
  AutoIPoEMode.standardIpip: [
    'standard-ipv6-remote',
    'standard-ipv6-interface-id',
    'standard-ipv4-address',
  ],
  AutoIPoEMode.v6PlusStaticIp: [
    'v6-plus-ipv6-remote',
    'v6-plus-ipv6-interface-id',
    'v6-plus-ipv4-address',
    'v6-plus-user-id',
    'v6-plus-password',
  ],
  AutoIPoEMode.transixStaticIp: [
    'transix-ipv6-remote',
    'transix-ipv6-interface-id',
    'transix-ipv4-address',
    'transix-update-user-id',
    'transix-update-password',
  ],
  AutoIPoEMode.asahiNetStaticIp: ['asahi-auth-key', 'asahi-auth-password'],
  AutoIPoEMode.xpassStaticIp: [
    'xpass-fqdn',
    'xpass-ddns-id',
    'xpass-ddns-password',
    'xpass-basic-auth-id',
    'xpass-basic-auth-password',
    'xpass-update-url',
    'xpass-ipv6-remote',
    'xpass-ipv4-address',
  ],
};

// E2E tests locate the Auto-IPoE editor's controls by these (constitution
// 11.2, 11.3). PnP shows the same section (issue #1937), so they are named
// after the feature, not a page.
void main() {
  group('the editor', () {
    Future<List<AutoIPoESettings>> pumpEditor(
        WidgetTester tester, AutoIPoEMode mode) async {
      final changes = <AutoIPoESettings>[];
      await tester.pumpWidget(
        testableWidget(
          locale: const Locale('en'),
          child: SingleChildScrollView(
            child: AutoIPoESection(
              settings: const AutoIPoESettings.init()
                  .copyWith(isEnabled: true, selectedMode: mode),
              status: const AutoIPoEStatus.init(),
              capabilities: const AutoIPoECapabilities(
                isSupported: true,
                supportedModes: _modes,
                blocksManualIPv6Configuration: true,
                requiresResetOnExit: true,
              ),
              isEditing: true,
              onChanged: changes.add,
            ),
          ),
        ),
      );
      return changes;
    }

    for (final mode in _modes) {
      testWidgets('${mode.value} shows its fields by identifier',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpEditor(tester, mode);

        final ids = [
          'auto-ipoe-mode',
          for (final field in _fieldsByMode[mode] ?? const <String>[])
            'auto-ipoe-field-$field',
        ];
        final found = identifierCounts(ids);
        semantics.dispose();

        expect(found.values, everyElement(1), reason: '$found');
      });
    }

    testWidgets('a test picks a mode by its identifier', (tester) async {
      final semantics = tester.ensureSemantics();
      final changes = await pumpEditor(tester, AutoIPoEMode.auto);

      await tester.tap(find.bySemanticsIdentifier('auto-ipoe-mode'));
      await tester.pumpAndSettle();
      // An item is keyed by its mode's name in kebab case.
      final items = identifierCounts([
        for (final key in [
          'auto',
          'biglobe-static-ip',
          'standard-ipip',
          'v6-plus-static-ip',
          'ocn-virtual-connect-static-ip',
          'transix-static-ip',
          'asahi-net-static-ip',
          'xpass-static-ip',
          'ocx-hikari-v6ix-static-ip',
        ])
          'auto-ipoe-mode-item-$key',
      ]);
      await tester.tap(
          find.bySemanticsIdentifier('auto-ipoe-mode-item-xpass-static-ip'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(items.values, everyElement(1), reason: '$items');
      expect(changes.last.selectedMode, AutoIPoEMode.xpassStaticIp);
    });

    testWidgets('a test types into a field by its identifier', (tester) async {
      final semantics = tester.ensureSemantics();
      final changes = await pumpEditor(tester, AutoIPoEMode.xpassStaticIp);

      await tester.enterText(
        find.descendant(
          of: find.bySemanticsIdentifier('auto-ipoe-field-xpass-fqdn'),
          matching: find.byType(EditableText),
        ),
        'example.jp',
      );
      semantics.dispose();

      expect(changes.last.xpassStaticIpSettings.fqdn, 'example.jp');
    });
  });
}
