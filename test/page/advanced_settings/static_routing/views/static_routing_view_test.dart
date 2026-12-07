import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/get_routing_settings.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/providers/static_routing_provider.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/providers/static_routing_rule_provider.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/providers/static_routing_state.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/static_routing_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/config.dart';
import '../../../../common/di.dart';
import '../../../../common/screen.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/static_routing_notifier_mocks.dart';

final _office = _route('Office VPN');
final _lab = _route('Lab',
    destinationLAN: '172.16.0.0',
    networkPrefixLength: 16,
    gateway: '192.168.1.6');

final _state = StaticRoutingState(
  setting: GetRoutingSettings(
    isNATEnabled: true,
    isDynamicRoutingEnabled: false,
    maxStaticRouteEntries: 10,
    entries: [_office, _lab],
  ),
);

/// An IP field's four octets (constitution 11.3).
List<String> _octets(String id) => [for (var i = 0; i < 4; i++) '$id-octet-$i'];

NamedStaticRouteEntry _route(
  String name, {
  String destinationLAN = '10.0.0.0',
  int networkPrefixLength = 24,
  String gateway = '192.168.1.5',
  String interface = 'LAN',
}) =>
    NamedStaticRouteEntry(
      name: name,
      settings: StaticRouteEntry(
        destinationLAN: destinationLAN,
        networkPrefixLength: networkPrefixLength,
        gateway: gateway,
        interface: interface,
      ),
    );

void main() {
  group('staticRouteKey', () {
    test('is an ASCII name in kebab case', () {
      expect(staticRouteKey(_route('Office VPN')), 'office-vpn');
      expect(staticRouteKey(_route('e2e_route_1')), 'e2e-route-1');
    });

    // Kebab case keeps only Latin letters and digits, which two such names
    // may share.
    test('is 8 hex digits of the SHA-256 of a name with a non-ASCII character',
        () {
      expect(staticRouteKey(_route('辦公室')), '8207dd70');
    });

    test('is none for a route the router reports without a name', () {
      expect(staticRouteKey(_route('')), 'none');
    });

    // A test that edits a route's addresses finds it by the same key.
    test('does not depend on the route\'s addresses or interface', () {
      expect(
        staticRouteKey(_route('Office VPN',
            destinationLAN: '172.16.0.0',
            networkPrefixLength: 16,
            gateway: '203.0.113.1',
            interface: 'Internet')),
        'office-vpn',
      );
    });
  });

  // E2E tests locate the page's controls by these (constitution 11.2, 11.3):
  // a route's actions are keyed by staticRouteKey, never by its position.
  group('identifiers', () {
    late MockStaticRoutingNotifier mockNotifier;

    mockDependencyRegister();

    setUp(() {
      mockNotifier = MockStaticRoutingNotifier();
      when(mockNotifier.build()).thenReturn(_state);
      when(mockNotifier.fetch(any)).thenAnswer((_) async => _state);
    });

    Future<void> pumpPage(WidgetTester tester, ScreenSize screen) async {
      await tester.setScreenSize(screen);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        child: const StaticRoutingView(),
        locale: const Locale('en'),
        config: LinksysRouteConfig(noNaviRail: true),
        overrides: [
          staticRoutingProvider.overrideWith(() => mockNotifier),
        ],
      ));
      await tester.pumpAndSettle();
    }

    const rowIds = [
      'static-route-add',
      'static-route-edit-office-vpn',
      'static-route-delete-office-vpn',
      'static-route-edit-lab',
      'static-route-delete-lab',
    ];

    testWidgets('a test picks dynamic routing by its item', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPage(tester, device480w);

      final found = identifierCounts([
        'static-route-mode',
        'static-route-mode-item-nat',
        'static-route-mode-item-dynamic-routing',
      ]);
      await tester.tap(
          find.bySemanticsIdentifier('static-route-mode-item-dynamic-routing'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      verify(mockNotifier
              .updateSettingNetwork(RoutingSettingNetwork.dynamicRouting))
          .called(1);
    });

    testWidgets('a mobile card is deleted by its route\'s name',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPage(tester, device480w);

      final found = identifierCounts(rowIds);
      await tester.tap(find.bySemanticsIdentifier('static-route-delete-lab'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      verify(mockNotifier.deleteRule(_lab)).called(1);
    });

    // An identifier does not change with state (constitution 11.3): a test
    // that found the row's save keeps it while it edits the route, its name,
    // which is the key, included.
    testWidgets(
        'a desktop row is edited in place, with the form\'s fields, and '
        'keeps its key', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPage(tester, device1440w);

      final rows = identifierCounts(rowIds);
      await tester
          .tap(find.bySemanticsIdentifier('static-route-edit-office-vpn'));
      await tester.pumpAndSettle();
      final editing = identifierCounts([
        'static-route-save-office-vpn',
        'static-route-cancel-office-vpn',
        'static-route-name',
        ..._octets('static-route-dest-ip'),
        ..._octets('static-route-subnet-mask'),
        ..._octets('static-route-gateway'),
        'static-route-interface',
      ]);
      await tester.enterText(
          find.bySemanticsIdentifier('static-route-gateway-octet-3'), '9');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('static-route-interface'));
      await tester.pumpAndSettle();
      final items = identifierCounts([
        'static-route-interface-item-lan',
        'static-route-interface-item-internet',
      ]);
      await tester
          .tap(find.bySemanticsIdentifier('static-route-interface-item-lan'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.bySemanticsIdentifier('static-route-name'), 'Office');
      await tester.pumpAndSettle();
      final afterEdit = identifierCounts([
        'static-route-save-office-vpn',
        'static-route-cancel-office-vpn',
        'static-route-save-office',
      ]);
      final edited = ProviderScope.containerOf(
              tester.element(find.byType(StaticRoutingView)))
          .read(staticRoutingRuleProvider)
          .rule;
      semantics.dispose();

      expect(rows.values, everyElement(1), reason: '$rows');
      expect(editing.values, everyElement(1), reason: '$editing');
      expect(items.values, everyElement(1), reason: '$items');
      expect(edited?.settings.gateway, '192.168.1.9', reason: 'the edit took');
      expect(edited?.name, 'Office', reason: 'the rename took');
      expect(afterEdit, {
        'static-route-save-office-vpn': 1,
        'static-route-cancel-office-vpn': 1,
        'static-route-save-office': 0,
      });
    });
  });
}
