import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/auto_master_status.dart';
import 'package:privacy_gui/core/jnap/models/device_info.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_exception.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_provider.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/pnp_admin_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../common/di.dart';
import '../../common/semantics_identifiers.dart';
import '../../common/testable_router.dart';
import '../../mocks/pnp_notifier_mocks.dart';
import '../../test_data/device_info_test_data.dart';

const _passwordIds = [
  'pnp-admin-password',
  'pnp-admin-password-location',
  'pnp-admin-login',
];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late MockPnpNotifier mockPnpNotifier;

  mockDependencyRegister();

  setUp(() {
    mockPnpNotifier = MockPnpNotifier();
    when(mockPnpNotifier.fetchDeviceInfo()).thenAnswer((_) async {});
  });

  void stubState({bool isUnconfigured = false}) =>
      when(mockPnpNotifier.build()).thenReturn(PnpState(
        deviceInfo:
            NodeDeviceInfo.fromJson(jsonDecode(testDeviceInfo)['output']),
        isUnconfigured: isUnconfigured,
      ));

  /// A router that asks for its admin password: the auto-login stops before
  /// it, so the page shows its form.
  void stubPasswordRequired() {
    stubState();
    when(mockPnpNotifier.checkRouterConfigured())
        .thenAnswer((_) async => throw ExceptionRouterUnconfigured());
  }

  Future<void> pumpPage(WidgetTester tester) async {
    // Tall enough that every control is on screen, where a tap lands.
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      child: const PnpAdminView(),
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
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the password form has its identifiers', (tester) async {
    stubPasswordRequired();
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final found = identifierCounts([..._passwordIds, 'pnp-admin-continue']);
    semantics.dispose();

    expect(found, {
      for (final id in _passwordIds) id: 1,
      'pnp-admin-continue': 0,
    });
  });

  testWidgets('Where is it says where the password is, and closes',
      (tester) async {
    stubPasswordRequired();
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester.tap(find.bySemanticsIdentifier('pnp-admin-password-location'));
    await tester.pumpAndSettle();
    final opened = identifierCounts(['pnp-admin-password-location-close']);
    await tester
        .tap(find.bySemanticsIdentifier('pnp-admin-password-location-close'));
    await tester.pumpAndSettle();
    final closed = identifierCounts(['pnp-admin-password-location-close']);
    semantics.dispose();

    expect(opened, {'pnp-admin-password-location-close': 1});
    expect(closed, {'pnp-admin-password-location-close': 0});
  });

  testWidgets('Log in checks the password typed', (tester) async {
    stubPasswordRequired();
    when(mockPnpNotifier.checkAdminPassword(any))
        .thenAnswer((_) async => throw ExceptionInvalidAdminPassword());
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester.enterText(
        find.bySemanticsIdentifier('pnp-admin-password'), 'admin123');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('pnp-admin-login'));
    await tester.pumpAndSettle();
    semantics.dispose();

    verify(mockPnpNotifier.checkAdminPassword('admin123')).called(1);
  });

  testWidgets('an unconfigured router offers Continue', (tester) async {
    stubState(isUnconfigured: true);
    when(mockPnpNotifier.checkRouterConfigured())
        .thenAnswer((_) async => throw ExceptionRouterUnconfigured());
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final found = identifierCounts([..._passwordIds, 'pnp-admin-continue']);
    semantics.dispose();

    expect(found, {
      for (final id in _passwordIds) id: 0,
      'pnp-admin-continue': 1,
    });
  });

  testWidgets('a router whose device info cannot be read offers Try Again',
      (tester) async {
    stubState();
    when(mockPnpNotifier.fetchDeviceInfo())
        .thenAnswer((_) async => throw ExceptionFetchDeviceInfo());
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final found = identifierCounts(['pnp-admin-try-again']);
    await tester.tap(find.bySemanticsIdentifier('pnp-admin-try-again'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(found, {'pnp-admin-try-again': 1});
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('losing the router while Auto Master runs offers a retry',
      (tester) async {
    stubState();
    when(mockPnpNotifier.checkRouterConfigured()).thenAnswer((_) async {});
    when(mockPnpNotifier.checkAdminPassword(any)).thenAnswer((_) async {});
    when(mockPnpNotifier.checkAutoMasterStatus())
        .thenAnswer((_) async => AutoMasterStatus.running);
    // The poll spends its budget, and the router does not answer after it.
    when(mockPnpNotifier.pollAutoMasterStatus())
        .thenAnswer((_) => Stream.fromIterable([null, null, null]));
    when(mockPnpNotifier.testConnectionReconnected())
        .thenAnswer((_) async => throw ExceptionNeedToReconnect());
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    final found = identifierCounts(['pnp-auto-master-retry']);
    await tester.tap(find.bySemanticsIdentifier('pnp-auto-master-retry'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(found, {'pnp-auto-master-retry': 1});
    // Once at entry, and again for the retry.
    verify(mockPnpNotifier.checkAutoMasterStatus()).called(2);
  });
}
