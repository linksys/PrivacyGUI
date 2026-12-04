import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/device_info.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_provider.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/pnp_setup_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../common/di.dart';
import '../../common/semantics_identifiers.dart';
import '../../common/testable_router.dart';
import '../../mocks/pnp_notifier_mocks.dart';
import '../../test_data/device_info_test_data.dart';

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
// The steps and the end of the save are in their own tests.
void main() {
  late MockPnpNotifier mockPnpNotifier;

  mockDependencyRegister();

  setUp(() {
    mockPnpNotifier = MockPnpNotifier();
    when(mockPnpNotifier.build()).thenReturn(PnpState(
        deviceInfo:
            NodeDeviceInfo.fromJson(jsonDecode(testDeviceInfo)['output'])));
  });

  testWidgets('a router whose data cannot be read offers Try Again',
      (tester) async {
    when(mockPnpNotifier.fetchData())
        .thenAnswer((_) async => throw Exception('unreachable'));
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(testableSingleRoute(
      child: const PnpSetupView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [pnpProvider.overrideWith(() => mockPnpNotifier)],
      extraRoutes: [
        LinksysRoute(
          path: '/home',
          name: RouteNamed.home,
          config: LinksysRouteConfig(noNaviRail: true),
          builder: (context, state) => const Text('home'),
        ),
      ],
    ));
    await tester.pumpAndSettle();

    final found = identifierCounts(['pnp-setup-try-again']);
    await tester.tap(find.bySemanticsIdentifier('pnp-setup-try-again'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(found, {'pnp-setup-try-again': 1});
    expect(find.text('home'), findsOneWidget);
  });
}
