import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/page/troubleshooting/_troubleshooting.dart';
import 'package:privacy_gui/providers/auth/_auth.dart';
import 'package:privacy_gui/route/constants.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';

/// The real notifier with the router taken out, recording what the page asks
/// of it.
class _RecordedTroubleshooting extends TroubleshootingNotifier {
  final fetches = <bool>[];
  final shares = <String>[];
  var factoryResets = 0;

  @override
  TroubleshootingState build() =>
      const TroubleshootingState(deviceStatusList: [], dhcpClientList: []);

  @override
  Future fetch({bool force = false}) async => fetches.add(force);

  @override
  Future sendRouterInfo({required String userEmailList}) async =>
      shares.add(userEmailList);

  @override
  Future factoryReset() async => factoryResets++;
}

/// A local login, which is offered Factory Reset, that records its logout.
class _LocalAuth extends AuthNotifier {
  var logouts = 0;

  @override
  Future<AuthState> build() async =>
      AuthState.empty().copyWith(loginType: LoginType.local);

  @override
  Future logout() async => logouts++;
}

const _pageIds = [
  'troubleshooting-refresh',
  'troubleshooting-ping',
  'troubleshooting-dhcp-client',
  'troubleshooting-share',
  'troubleshooting-factory-reset',
];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late _RecordedTroubleshooting router;
  late _LocalAuth auth;

  mockDependencyRegister();

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    router = _RecordedTroubleshooting();
    auth = _LocalAuth();
    // The page reads the login type once, so it has to be settled before the
    // page builds - as it is in the app, where login precedes this page.
    final container = ProviderContainer(overrides: [
      troubleshootingProvider.overrideWith(() => router),
      authProvider.overrideWith(() => auth),
    ]);
    addTearDown(container.dispose);
    await container.read(authProvider.future);
    await tester.pumpWidget(testableSingleRoute(
      provider: container,
      locale: const Locale('en'),
      extraRoutes: [
        GoRoute(
          name: RouteNamed.troubleshootingPing,
          path: '/${RouteNamed.troubleshootingPing}',
          builder: (context, state) => const Text('ping page'),
        ),
      ],
      child: const TroubleshootingView(),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapId(WidgetTester tester, String id) async {
    await tester.tap(find.bySemanticsIdentifier(id));
    await tester.pumpAndSettle();
  }

  testWidgets('a test refreshes the page and opens Ping', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final found = identifierCounts(_pageIds);
    await tapId(tester, 'troubleshooting-refresh');
    await tapId(tester, 'troubleshooting-ping');
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {for (final id in _pageIds) id: 1});
    // The page fetches once as it opens, then once for the refresh.
    expect(router.fetches, [false, true]);
    expect(find.text('ping page'), findsOneWidget);
  });

  testWidgets('a test opens and closes the DHCP client list', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tapId(tester, 'troubleshooting-dhcp-client');
    final open = identifierCounts(['troubleshooting-dhcp-close']);
    await tapId(tester, 'troubleshooting-dhcp-close');
    final closed = identifierCounts(['troubleshooting-dhcp-close']);
    semantics.dispose();

    expect(open, {'troubleshooting-dhcp-close': 1});
    expect(closed, {'troubleshooting-dhcp-close': 0});
  });

  testWidgets('a test shares the router info with an email', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tapId(tester, 'troubleshooting-share');
    final sendLogs = identifierCounts(['troubleshooting-share-continue']);
    await tapId(tester, 'troubleshooting-share-continue');
    final verifyEmail = identifierCounts([
      'troubleshooting-share-email',
      'troubleshooting-share-cancel',
      'troubleshooting-share-send',
    ]);
    await tester.enterText(
        find.bySemanticsIdentifier('troubleshooting-share-email'),
        'admin@example.com');
    await tapId(tester, 'troubleshooting-share-send');
    semantics.dispose();

    expect(sendLogs, {'troubleshooting-share-continue': 1});
    expect(verifyEmail.values, everyElement(1), reason: '$verifyEmail');
    expect(router.shares, ['admin@example.com']);
  });

  testWidgets('a test cancels the email of the shared router info',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tapId(tester, 'troubleshooting-share');
    await tapId(tester, 'troubleshooting-share-continue');
    await tapId(tester, 'troubleshooting-share-cancel');
    final closed = identifierCounts(['troubleshooting-share-send']);
    semantics.dispose();

    expect(closed, {'troubleshooting-share-send': 0});
    expect(router.shares, isEmpty);
  });

  testWidgets('a test backs out of Factory Reset, then confirms it',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tapId(tester, 'troubleshooting-factory-reset');
    final dialog = identifierCounts([
      'troubleshooting-factory-reset-cancel',
      'troubleshooting-factory-reset-confirm',
    ]);
    await tapId(tester, 'troubleshooting-factory-reset-cancel');
    final resetsAfterCancel = router.factoryResets;
    await tapId(tester, 'troubleshooting-factory-reset');
    await tapId(tester, 'troubleshooting-factory-reset-confirm');
    semantics.dispose();

    expect(dialog.values, everyElement(1), reason: '$dialog');
    expect(resetsAfterCancel, 0);
    expect(router.factoryResets, 1);
    expect(auth.logouts, 1);
  });
}
