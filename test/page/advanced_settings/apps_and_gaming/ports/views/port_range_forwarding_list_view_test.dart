import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/port_range_forwarding_rule.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ports/_ports.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/config.dart';
import '../../../../../common/di.dart';
import '../../../../../common/screen.dart';
import '../../../../../common/semantics_identifiers.dart';
import '../../../../../common/test_responsive_widget.dart';
import '../../../../../common/testable_router.dart';
import '../../../../../mocks/port_range_forwarding_list_notifier_mocks.dart';

/// Two rules on one range and with one name, which only their protocols tell
/// apart.
final _tcp = _rule(
    firstExternalPort: 5000,
    lastExternalPort: 5100,
    protocol: 'TCP',
    description: 'Game');
final _udp = _rule(
    firstExternalPort: 5000,
    lastExternalPort: 5100,
    protocol: 'UDP',
    description: 'Game');

PortRangeForwardingRule _rule({
  required int firstExternalPort,
  required int lastExternalPort,
  required String protocol,
  String description = 'Game',
}) =>
    PortRangeForwardingRule(
      isEnabled: true,
      firstExternalPort: firstExternalPort,
      lastExternalPort: lastExternalPort,
      protocol: protocol,
      internalServerIPAddress: '192.168.1.150',
      description: description,
    );

void main() {
  group('portRangeForwardingRuleKey', () {
    test('is the external port range and the protocol, in lower case', () {
      expect(
        portRangeForwardingRuleKey(_rule(
            firstExternalPort: 5000, lastExternalPort: 5100, protocol: 'TCP')),
        '5000-5100-tcp',
      );
      expect(
        portRangeForwardingRuleKey(_rule(
            firstExternalPort: 80, lastExternalPort: 80, protocol: 'UDP')),
        '80-80-udp',
      );
      expect(
        portRangeForwardingRuleKey(_rule(
            firstExternalPort: 22, lastExternalPort: 23, protocol: 'Both')),
        '22-23-both',
      );
    });

    // Two rules may share a name, and a name in another script has no
    // kebab-case letters, so the name is left out.
    test('does not depend on the rule\'s name', () {
      expect(
        portRangeForwardingRuleKey(_rule(
            firstExternalPort: 22,
            lastExternalPort: 23,
            protocol: 'Both',
            description: '遊戲主機')),
        '22-23-both',
      );
    });
  });

  // E2E tests locate the list's controls by these (constitution 11.2, 11.3):
  // a rule's actions are keyed by portRangeForwardingRuleKey, never by its
  // position.
  group('identifiers', () {
    late MockPortRangeForwardingListNotifier mockNotifier;

    mockDependencyRegister();

    setUp(() {
      mockNotifier = MockPortRangeForwardingListNotifier();
      when(mockNotifier.build())
          .thenReturn(PortRangeForwardingListState(rules: [_tcp, _udp]));
    });

    Future<void> pumpList(WidgetTester tester, ScreenSize screen) async {
      await tester.setScreenSize(screen);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        child: const PortRangeForwardingListView(),
        locale: const Locale('en'),
        config: LinksysRouteConfig(noNaviRail: true),
        overrides: [
          portRangeForwardingListProvider.overrideWith(() => mockNotifier),
        ],
      ));
      await tester.pumpAndSettle();
    }

    const rowIds = [
      'pf-range-add',
      'pf-range-edit-5000-5100-tcp',
      'pf-range-delete-5000-5100-tcp',
      'pf-range-edit-5000-5100-udp',
      'pf-range-delete-5000-5100-udp',
    ];

    testWidgets('a mobile card is deleted by its rule\'s key', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpList(tester, device480w);

      final found = identifierCounts(rowIds);
      await tester
          .tap(find.bySemanticsIdentifier('pf-range-delete-5000-5100-udp'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      verify(mockNotifier.deleteRule(_udp)).called(1);
    });

    // An identifier does not change with state (constitution 11.3): a test
    // that found the row's save keeps it while it edits the key's own fields.
    testWidgets(
        'a desktop row is edited in place, with the form\'s fields, and '
        'keeps its key', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpList(tester, device1440w);

      final rows = identifierCounts(rowIds);
      await tester
          .tap(find.bySemanticsIdentifier('pf-range-edit-5000-5100-tcp'));
      await tester.pumpAndSettle();
      final editing = identifierCounts([
        'pf-range-save-5000-5100-tcp',
        'pf-range-cancel-5000-5100-tcp',
        'pf-range-description',
        'pf-range-external-port-start',
        'pf-range-external-port-end',
        'pf-range-protocol',
        'pf-range-internal-ip-octet-0',
        'pf-range-internal-ip-octet-1',
        'pf-range-internal-ip-octet-2',
        'pf-range-internal-ip-octet-3',
      ]);
      await tester.enterText(
          find.bySemanticsIdentifier('pf-range-external-port-end'), '5200');
      await tester.pumpAndSettle();
      final afterEdit = identifierCounts([
        'pf-range-save-5000-5100-tcp',
        'pf-range-cancel-5000-5100-tcp',
        'pf-range-save-5000-5200-tcp',
      ]);
      final edited = ProviderScope.containerOf(
              tester.element(find.byType(PortRangeForwardingListView)))
          .read(portRangeForwardingRuleProvider)
          .rule;
      semantics.dispose();

      expect(rows.values, everyElement(1), reason: '$rows');
      expect(editing.values, everyElement(1), reason: '$editing');
      expect(edited?.lastExternalPort, 5200, reason: 'the edit took');
      expect(afterEdit, {
        'pf-range-save-5000-5100-tcp': 1,
        'pf-range-cancel-5000-5100-tcp': 1,
        'pf-range-save-5000-5200-tcp': 0,
      });
    });
  });
}
