import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_state.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_state.dart';
import 'package:privacy_gui/page/vpn/providers/vpn_notifier.dart';
import 'package:privacy_gui/page/vpn/providers/vpn_state.dart';
import 'package:privacy_gui/page/vpn/views/vpn_status_tile.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../test_data/device_manager_test_state.dart';

/// A VPN notifier whose save always fails, the way a refused or failed write
/// does. Everything else is the real notifier.
class _FailingSaveVPN extends VPNNotifier {
  @override
  VPNState build() => const VPNState.init();

  @override
  Future<VPNState> save() async {
    // Fails after a round trip, as a real save does. doSomethingWithSpinner
    // only attaches to the task once its spinner is up, about 100 ms in.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    throw Exception('save failed');
  }
}

class _FakeDeviceManager extends DeviceManagerNotifier {
  @override
  DeviceManagerState build() =>
      DeviceManagerState.fromMap(deviceManagerTestData);
}

class _FakeDashboardHome extends DashboardHomeNotifier {
  @override
  DashboardHomeState build() => const DashboardHomeState();
}

/// Counts saves instead of making them.
class _CountingVPN extends VPNNotifier {
  int saves = 0;

  @override
  VPNState build() => const VPNState.init();

  @override
  Future<VPNState> save() async {
    saves++;
    return state;
  }
}

void main() {
  mockDependencyRegister();

  Future<ProviderContainer> pumpTile(WidgetTester tester, VPNNotifier vpn,
      {AccessPolicy policy = AccessPolicy.full}) async {
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(overrides: [
      vpnProvider.overrideWith(() => vpn),
      deviceManagerProvider.overrideWith(_FakeDeviceManager.new),
      dashboardHomeProvider.overrideWith(_FakeDashboardHome.new),
      accessPolicyProvider.overrideWithValue(policy),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(testableSingleRoute(
      provider: container,
      locale: const Locale('en'),
      child: const Scaffold(body: VPNStatusTile()),
      // A blocked switch leaves the tap to the card under it, which opens VPN
      // settings - navigation, not a write.
      extraRoutes: [
        LinksysRoute(
          name: RouteNamed.settingsVPN,
          path: '/vpn-settings',
          builder: (context, state) => const Text('VPN settings page'),
        ),
      ],
    ));
    await tester.pumpAndSettle();
    return container;
  }

  // #1637: in read-only mode the switch is blocked before it can save.
  testWidgets('read-only mode blocks the switch', (tester) async {
    final vpn = _CountingVPN();
    await pumpTile(tester, vpn, policy: const AccessPolicy(canWrite: false));

    expect(find.byTooltip('This feature is unavailable in remote mode'),
        findsOneWidget);

    await tester.tap(find.byType(AppSwitch), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(vpn.saves, 0, reason: 'the switch never reached the save');
    expect(vpn.state.settings.serviceSettings.enabled, isFalse);
  });

  // #1637: the toggle set the new value on state before saving, and nothing
  // put it back when the save failed. Polling refreshes only the tunnel status,
  // so the switch went on showing a VPN the router never turned on.
  testWidgets('a failed save puts the switch back', (tester) async {
    final container = await pumpTile(tester, _FailingSaveVPN());
    expect(tester.widget<AppSwitch>(find.byType(AppSwitch)).value, isFalse);

    await tester.tap(find.byType(AppSwitch));
    await tester.pumpAndSettle();

    expect(tester.widget<AppSwitch>(find.byType(AppSwitch)).value, isFalse,
        reason: 'the router never turned it on');
    expect(
        container.read(vpnProvider).settings.serviceSettings.enabled, isFalse);
  });

  // The dashboard shows the tile, so its identifiers are its own, whichever
  // page shows it.
  testWidgets('a test toggles the VPN and opens its settings by identifiers',
      (tester) async {
    final vpn = _CountingVPN();
    final semantics = tester.ensureSemantics();
    await pumpTile(tester, vpn);

    final found =
        identifierCounts(['vpn-status-tile', 'vpn-status-tile-enabled']);
    await tester.tap(find.bySemanticsIdentifier('vpn-status-tile-enabled'));
    await tester.pumpAndSettle();
    final savesBeforeCard = vpn.saves;
    await tester.tap(find.bySemanticsIdentifier('vpn-status-tile'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {'vpn-status-tile': 1, 'vpn-status-tile-enabled': 1});
    expect(savesBeforeCard, 1);
    expect(vpn.state.settings.serviceSettings.enabled, isTrue);
    expect(find.text('VPN settings page'), findsOneWidget);
  });
}
