import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/device_info.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_provider.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/pnp_waiting_modem_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/pnp_notifier_mocks.dart';
import '../../../../test_data/device_info_test_data.dart';

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late MockPnpNotifier mockPnpNotifier;

  mockDependencyRegister();

  setUp(() {
    mockPnpNotifier = MockPnpNotifier();
    when(mockPnpNotifier.build()).thenReturn(PnpState(
        deviceInfo:
            NodeDeviceInfo.fromJson(jsonDecode(testDeviceInfo)['output'])));
    when(mockPnpNotifier.checkInternetConnection(any)).thenAnswer((_) async {});
  });

  Future<void> pumpPage(WidgetTester tester) async {
    // Tall enough that every control is on screen, where a tap lands.
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      child: const PnpWaitingModemView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [pnpProvider.overrideWith(() => mockPnpNotifier)],
      extraRoutes: [
        LinksysRoute(
          path: '/pnp',
          name: RouteNamed.pnp,
          config: LinksysRouteConfig(noNaviRail: true),
          builder: (context, state) => const Text('pnp'),
        ),
      ],
    ));
    // The page asks for the modem back once its countdown has run out.
    await tester.pumpAndSettle();
  }

  testWidgets('plugging the modem back in checks the internet again',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final before = identifierCounts(['pnp-waiting-modem-plugged-in']);
    await tester
        .tap(find.bySemanticsIdentifier('pnp-waiting-modem-plugged-in'));
    await tester.pump();
    final after = identifierCounts(['pnp-waiting-modem-plugged-in']);
    // The page waits five seconds for the modem to start up.
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
    semantics.dispose();

    expect(before, {'pnp-waiting-modem-plugged-in': 1});
    expect(after, {'pnp-waiting-modem-plugged-in': 0});
    verify(mockPnpNotifier.checkInternetConnection(30)).called(1);
    expect(find.text('pnp'), findsOneWidget);
  });
}
