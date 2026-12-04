import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/device_info.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_provider.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/pnp_no_internet_connection_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/pnp_notifier_mocks.dart';
import '../../../../test_data/device_info_test_data.dart';

const _ids = [
  'pnp-no-internet-restart-modem',
  'pnp-no-internet-enter-isp',
  'pnp-no-internet-log-in',
  'pnp-no-internet-try-again',
];

LinksysRoute _landing(String name) => LinksysRoute(
      path: '/$name',
      name: name,
      config: LinksysRouteConfig(noNaviRail: true),
      builder: (context, state) => Text(name),
    );

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late MockPnpNotifier mockPnpNotifier;

  mockDependencyRegister();

  setUp(() {
    mockPnpNotifier = MockPnpNotifier();
    when(mockPnpNotifier.build()).thenReturn(PnpState(
        deviceInfo:
            NodeDeviceInfo.fromJson(jsonDecode(testDeviceInfo)['output'])));
  });

  Future<void> pumpPage(WidgetTester tester,
      {Map<String, dynamic> args = const {}}) async {
    // Tall enough that every control is on screen, where a tap lands.
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      child: PnpNoInternetConnectionView(args: args),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [pnpProvider.overrideWith(() => mockPnpNotifier)],
      extraRoutes: [
        _landing(RouteNamed.pnpUnplugModem),
        _landing(RouteNamed.pnpConfig),
        _landing(RouteNamed.pnp),
      ],
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('each way out has its identifier', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final found = identifierCounts(_ids);
    semantics.dispose();

    expect(found, {for (final id in _ids) id: 1});
  });

  testWidgets('from the dashboard, it offers no router log-in', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, args: {'from': 'dashboard'});

    final found = identifierCounts(_ids);
    semantics.dispose();

    expect(found, {for (final id in _ids) id: 1, 'pnp-no-internet-log-in': 0});
  });

  testWidgets('restarting the modem starts with unplugging it', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester
        .tap(find.bySemanticsIdentifier('pnp-no-internet-restart-modem'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(find.text(RouteNamed.pnpUnplugModem), findsOneWidget);
  });

  testWidgets('logging in to the router forces the setup log-in',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester.tap(find.bySemanticsIdentifier('pnp-no-internet-log-in'));
    await tester.pumpAndSettle();
    semantics.dispose();

    verify(mockPnpNotifier.setForceLogin(true)).called(1);
    expect(find.text(RouteNamed.pnpConfig), findsOneWidget);
  });

  testWidgets('trying again goes back to setup', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester.tap(find.bySemanticsIdentifier('pnp-no-internet-try-again'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(find.text(RouteNamed.pnp), findsOneWidget);
  });
}
