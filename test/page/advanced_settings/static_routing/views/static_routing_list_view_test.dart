import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/get_routing_settings.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/providers/static_routing_provider.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/providers/static_routing_state.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/static_routing_list_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/static_routing_notifier_mocks.dart';

NamedStaticRouteEntry _route(String name, String destinationLAN) =>
    NamedStaticRouteEntry(
      name: name,
      settings: StaticRouteEntry(
        destinationLAN: destinationLAN,
        networkPrefixLength: 24,
        gateway: '192.168.1.5',
        interface: 'LAN',
      ),
    );

// E2E tests would locate the list's controls by these (constitution 11.2,
// 11.3): the same as StaticRoutingView's, a route's keyed by staticRouteKey.
void main() {
  mockDependencyRegister();

  testWidgets('the add card and each route\'s edit have identifiers',
      (tester) async {
    final mockNotifier = MockStaticRoutingNotifier();
    when(mockNotifier.build()).thenReturn(StaticRoutingState(
      setting: GetRoutingSettings(
        isNATEnabled: true,
        isDynamicRoutingEnabled: false,
        maxStaticRouteEntries: 10,
        entries: [
          _route('Office VPN', '10.0.0.0'),
          _route('Lab', '172.16.0.0'),
        ],
      ),
    ));
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(testableSingleRoute(
      child: const StaticRoutingListView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [
        staticRoutingProvider.overrideWith(() => mockNotifier),
      ],
    ));
    await tester.pumpAndSettle();

    final found = identifierCounts([
      'static-route-add',
      'static-route-edit-office-vpn',
      'static-route-edit-lab',
    ]);
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
  });
}
