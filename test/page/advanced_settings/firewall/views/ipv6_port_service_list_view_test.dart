import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/ipv6_firewall_rule.dart';
import 'package:privacy_gui/page/advanced_settings/firewall/_firewall.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/config.dart';
import '../../../../common/di.dart';
import '../../../../common/screen.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/ipv6_port_service_list_notifier_mocks.dart';

/// Two rules on one range, with one name and one address, which only their
/// protocols tell apart.
final _tcp = _rule(firstPort: 8000, lastPort: 8010, protocol: 'TCP');
final _udp = _rule(firstPort: 8000, lastPort: 8010, protocol: 'UDP');

IPv6FirewallRule _rule({
  required int firstPort,
  required int lastPort,
  required String protocol,
  String description = 'Game',
  String ipv6Address = '2001:db8::10',
}) =>
    IPv6FirewallRule(
      isEnabled: true,
      description: description,
      ipv6Address: ipv6Address,
      portRanges: [
        PortRange(protocol: protocol, firstPort: firstPort, lastPort: lastPort),
      ],
    );

void main() {
  group('ipv6PortServiceRuleKey', () {
    test('is the port range and the protocol, in lower case', () {
      expect(
        ipv6PortServiceRuleKey(
            _rule(firstPort: 8000, lastPort: 8010, protocol: 'TCP')),
        '8000-8010-tcp',
      );
      expect(
        ipv6PortServiceRuleKey(
            _rule(firstPort: 80, lastPort: 80, protocol: 'UDP')),
        '80-80-udp',
      );
      expect(
        ipv6PortServiceRuleKey(
            _rule(firstPort: 22, lastPort: 23, protocol: 'Both')),
        '22-23-both',
      );
    });

    // Two rules may share a name or an address, and a name in another script
    // has no kebab-case letters, so both are left out.
    test('does not depend on the rule\'s name or address', () {
      expect(
        ipv6PortServiceRuleKey(_rule(
            firstPort: 22,
            lastPort: 23,
            protocol: 'Both',
            description: '遊戲主機',
            ipv6Address: '2001:db8::99')),
        '22-23-both',
      );
    });

    // The list shows such a rule as 0 to 0 on both protocols.
    test('is 0-0-both for a rule the router reports without a port range', () {
      expect(
        ipv6PortServiceRuleKey(const IPv6FirewallRule(
            isEnabled: true,
            description: 'Game',
            ipv6Address: '2001:db8::10',
            portRanges: [])),
        '0-0-both',
      );
    });
  });

  // E2E tests locate the list's controls by these (constitution 11.2, 11.3):
  // a rule's actions are keyed by ipv6PortServiceRuleKey, never by its
  // position.
  group('identifiers', () {
    late MockIpv6PortServiceListNotifier mockNotifier;

    mockDependencyRegister();

    setUp(() {
      mockNotifier = MockIpv6PortServiceListNotifier();
      when(mockNotifier.build())
          .thenReturn(Ipv6PortServiceListState(rules: [_tcp, _udp]));
    });

    Future<void> pumpList(WidgetTester tester, ScreenSize screen) async {
      await tester.setScreenSize(screen);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        child: const Ipv6PortServiceListView(),
        locale: const Locale('en'),
        config: LinksysRouteConfig(noNaviRail: true),
        overrides: [
          ipv6PortServiceListProvider.overrideWith(() => mockNotifier),
        ],
      ));
      await tester.pumpAndSettle();
    }

    const rowIds = [
      'ipv6-rule-add',
      'ipv6-rule-edit-8000-8010-tcp',
      'ipv6-rule-delete-8000-8010-tcp',
      'ipv6-rule-edit-8000-8010-udp',
      'ipv6-rule-delete-8000-8010-udp',
    ];

    testWidgets('a mobile card is deleted by its rule\'s key', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpList(tester, device480w);

      final found = identifierCounts(rowIds);
      await tester
          .tap(find.bySemanticsIdentifier('ipv6-rule-delete-8000-8010-udp'));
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
          .tap(find.bySemanticsIdentifier('ipv6-rule-edit-8000-8010-tcp'));
      await tester.pumpAndSettle();
      final editing = identifierCounts([
        'ipv6-rule-save-8000-8010-tcp',
        'ipv6-rule-cancel-8000-8010-tcp',
        'ipv6-rule-description',
        'ipv6-rule-protocol',
        'ipv6-rule-address',
        'ipv6-rule-select-device',
        'ipv6-rule-start-port',
        'ipv6-rule-end-port',
      ]);
      await tester.enterText(
          find.bySemanticsIdentifier('ipv6-rule-end-port'), '8020');
      await tester.pumpAndSettle();
      final afterEdit = identifierCounts([
        'ipv6-rule-save-8000-8010-tcp',
        'ipv6-rule-cancel-8000-8010-tcp',
        'ipv6-rule-save-8000-8020-tcp',
      ]);
      final edited = ProviderScope.containerOf(
              tester.element(find.byType(Ipv6PortServiceListView)))
          .read(ipv6PortServiceRuleProvider)
          .rule;
      semantics.dispose();

      expect(rows.values, everyElement(1), reason: '$rows');
      expect(editing.values, everyElement(1), reason: '$editing');
      expect(edited?.portRanges.first.lastPort, 8020, reason: 'the edit took');
      expect(afterEdit, {
        'ipv6-rule-save-8000-8010-tcp': 1,
        'ipv6-rule-cancel-8000-8010-tcp': 1,
        'ipv6-rule-save-8000-8020-tcp': 0,
      });
    });
  });
}
