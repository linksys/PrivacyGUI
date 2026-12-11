import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/instant_verify/models/diagnostic_client.dart';
import 'package:privacy_gui/page/instant_verify/models/mesh_node_info.dart';
import 'package:privacygui_widgets/widgets/card/list_card.dart';
import 'package:privacygui_widgets/widgets/card/setting_card.dart';
import 'package:privacygui_widgets/widgets/label/status_label.dart';
import 'package:privacy_gui/page/instant_verify/providers/instant_verify_pivot_provider.dart';
import 'package:privacy_gui/page/instant_verify/providers/instant_verify_pivot_state.dart';
import 'package:privacy_gui/page/instant_verify/views/my_network_tab_view.dart';

import '../../../common/di.dart';
import '../../../common/testable_widget.dart';
import '../../../mocks/fake_instant_verify_pivot_notifier.dart';

// ── State factories ────────────────────────────────────────────────────────

InstantVerifyPivotState _connectedState() {
  return const InstantVerifyPivotState(
    phase: PivotLoadPhase.complete,
    browserTestStep: 'complete',
    wanStatus: {
      'wanStatus': 'Connected',
      'wanConnection': {'ipAddress': '73.12.45.89', 'gateway': '73.12.0.1'},
      'detectedWANType': 'DHCP',
    },
    deviceInfo: {'modelNumber': 'MX6200', 'firmwareVersion': '1.0.6.215469'},
    routerHealth: {'uptimeInSeconds': 172800}, // 2 days
    firmwareUpdate: {'firmwareUpdateStatus': 'UpToDate'},
    clients: [],
  );
}

InstantVerifyPivotState _disconnectedState() {
  return const InstantVerifyPivotState(
    phase: PivotLoadPhase.complete,
    browserTestStep: 'complete',
    wanStatus: {'wanStatus': 'Disconnected'},
    deviceInfo: {'modelNumber': 'MX6200'},
    routerHealth: {'uptimeInSeconds': 86400},
    clients: [],
  );
}

InstantVerifyPivotState _firmwareUpdateState() {
  return const InstantVerifyPivotState(
    phase: PivotLoadPhase.complete,
    browserTestStep: 'complete',
    wanStatus: {'wanStatus': 'Connected', 'wanConnection': {'ipAddress': '10.0.0.1'}},
    deviceInfo: {'modelNumber': 'MX6200', 'firmwareVersion': '1.0.6.215469'},
    routerHealth: {'uptimeInSeconds': 3600},
    firmwareUpdate: {
      'firmwareUpdateStatus': 'UpdateAvailable',
      'availableUpdate': {'firmwareVersion': '1.0.8.220100'},
    },
    clients: [],
  );
}

InstantVerifyPivotState _highUptimeState() {
  return const InstantVerifyPivotState(
    phase: PivotLoadPhase.complete,
    browserTestStep: 'complete',
    wanStatus: {'wanStatus': 'Connected', 'wanConnection': {'ipAddress': '10.0.0.1'}},
    deviceInfo: {'modelNumber': 'MX6200'},
    routerHealth: {'uptimeInSeconds': 2592000 + 86400}, // 31 days
    firmwareUpdate: {'firmwareUpdateStatus': 'UpToDate'},
    clients: [],
  );
}

InstantVerifyPivotState _meshState() {
  return const InstantVerifyPivotState(
    phase: PivotLoadPhase.complete,
    browserTestStep: 'complete',
    wanStatus: {'wanStatus': 'Connected', 'wanConnection': {'ipAddress': '10.0.0.1'}},
    deviceInfo: {'modelNumber': 'MX6200'},
    routerHealth: {'uptimeInSeconds': 3600},
    firmwareUpdate: {'firmwareUpdateStatus': 'UpToDate'},
    meshNodes: [
      MeshNodeInfo(deviceId: 'router', name: 'Router', isController: true),
      MeshNodeInfo(
        deviceId: 'sat-1',
        name: 'Living Room',
        isController: false,
        backhaulType: 'Wireless',
        backhaulRssi: -55,
      ),
      MeshNodeInfo(
        deviceId: 'sat-2',
        name: 'Bedroom',
        isController: false,
        backhaulType: 'Wireless',
        backhaulRssi: -75,
      ),
      MeshNodeInfo(
        deviceId: 'sat-3',
        name: 'Office',
        isController: false,
        backhaulType: 'Wired',
      ),
    ],
    clientToNodeId: {
      '00:00:00:00:00:01': 'router',
      '00:00:00:00:00:02': 'sat-1',
      '00:00:00:00:00:03': 'sat-1',
    },
    clients: [],
  );
}

InstantVerifyPivotState _guestEnabledState() {
  return const InstantVerifyPivotState(
    phase: PivotLoadPhase.complete,
    browserTestStep: 'complete',
    wanStatus: {'wanStatus': 'Connected', 'wanConnection': {'ipAddress': '10.0.0.1'}},
    deviceInfo: {'modelNumber': 'MX6200'},
    routerHealth: {'uptimeInSeconds': 3600},
    clients: [],
    guestNetwork: {
      'isGuestNetworkEnabled': true,
      'guestDeviceCount': 3,
    },
  );
}

InstantVerifyPivotState _guestDisabledState() {
  return const InstantVerifyPivotState(
    phase: PivotLoadPhase.complete,
    browserTestStep: 'complete',
    wanStatus: {'wanStatus': 'Connected', 'wanConnection': {'ipAddress': '10.0.0.1'}},
    deviceInfo: {'modelNumber': 'MX6200'},
    routerHealth: {'uptimeInSeconds': 3600},
    clients: [],
    guestNetwork: {
      'isGuestNetworkEnabled': false,
    },
  );
}

Widget _buildTab(InstantVerifyPivotState state) {
  final notifier = FakeInstantVerifyPivotNotifier(state);
  return testableWidget(
    overrides: [
      instantVerifyPivotProvider.overrideWith(() => notifier),
    ],
    child: const MyNetworkTab(),
  );
}

void main() {
  mockDependencyRegister();

  group('MyNetworkTab — loading', () {
    testWidgets('shows spinner when loading', (tester) async {
      await tester.pumpWidget(_buildTab(
        const InstantVerifyPivotState(phase: PivotLoadPhase.loading),
      ));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('MyNetworkTab — Internet Connection', () {
    testWidgets('shows Connected status when WAN up', (tester) async {
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      expect(find.text('Internet Connection'), findsOneWidget);
      expect(find.text('Connected'), findsOneWidget);
    });

    testWidgets('shows connection type', (tester) async {
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      expect(find.text('DHCP'), findsOneWidget);
    });

    testWidgets('shows full IP address unmasked', (tester) async {
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      expect(find.text('73.12.45.89'), findsOneWidget);
    });

    testWidgets('shows Not Connected and restart button when WAN down',
        (tester) async {
      await tester.pumpWidget(_buildTab(_disconnectedState()));
      await tester.pumpAndSettle();
      expect(find.text('Not Connected'), findsOneWidget);
      expect(find.text('Restart Router'), findsOneWidget);
    });

    testWidgets('no restart button when connected', (tester) async {
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      // Internet section should not show restart button
      expect(find.text('Restart Router'), findsNothing);
    });
  });

  group('MyNetworkTab — Your Router', () {
    testWidgets('shows router model', (tester) async {
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      expect(find.text('Your Router'), findsOneWidget);
      expect(find.text('MX6200'), findsOneWidget);
    });

    testWidgets('shows Up to date when no firmware update', (tester) async {
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      expect(find.text('Up to date'), findsOneWidget);
    });

    testWidgets('shows Update available with button', (tester) async {
      await tester.pumpWidget(_buildTab(_firmwareUpdateState()));
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsOneWidget);
      expect(find.text('Update Now'), findsOneWidget);
    });

    testWidgets('shows uptime warning at 30+ days', (tester) async {
      await tester.pumpWidget(_buildTab(_highUptimeState()));
      await tester.pumpAndSettle();
      expect(find.textContaining('31 days'), findsOneWidget);
      expect(find.textContaining('restart may help'), findsOneWidget);
      expect(find.text('Restart Router'), findsOneWidget);
    });

    testWidgets('no uptime warning under 30 days', (tester) async {
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      expect(find.textContaining('restart may help'), findsNothing);
    });
  });

  group('MyNetworkTab — Satellite Nodes', () {
    testWidgets('not shown for single router', (tester) async {
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      expect(find.text('Your Child Nodes'), findsNothing);
    });

    testWidgets('shows satellite nodes in mesh', (tester) async {
      await tester.pumpWidget(_buildTab(_meshState()));
      await tester.pumpAndSettle();
      expect(find.text('Your Child Nodes'), findsOneWidget);
      // Nodes now show their user-assigned names, not hardcoded "Child Node N".
      expect(find.text('Living Room'), findsOneWidget);
      expect(find.text('Bedroom'), findsOneWidget);
      expect(find.text('Office'), findsOneWidget);
    });

    testWidgets('shows backhaul quality labels', (tester) async {
      await tester.pumpWidget(_buildTab(_meshState()));
      await tester.pumpAndSettle();
      // sat-1: -55 = Good wireless, sat-2: -75 = Weak wireless, sat-3: Wired
      expect(find.textContaining('Good'), findsAtLeast(1));
      expect(find.textContaining('Weak'), findsAtLeast(1));
      expect(find.text('Connected by Ethernet'), findsOneWidget);
    });

    testWidgets('weak backhaul shows move advice', (tester) async {
      await tester.pumpWidget(_buildTab(_meshState()));
      await tester.pumpAndSettle();
      expect(
          find.textContaining('weak connection to your router'), findsOneWidget);
    });

    testWidgets('shows device count per node', (tester) async {
      await tester.pumpWidget(_buildTab(_meshState()));
      await tester.pumpAndSettle();
      // sat-1 has 2 devices, others have 0
      expect(find.text('2 devices connected'), findsOneWidget);
      expect(find.text('0 devices connected'), findsAtLeast(1));
    });

    testWidgets('backhaul speed shown when available', (tester) async {
      final state = const InstantVerifyPivotState(
        phase: PivotLoadPhase.complete,
        browserTestStep: 'complete',
        wanStatus: {'wanStatus': 'Connected', 'wanConnection': {'ipAddress': '10.0.0.1'}},
        deviceInfo: {'modelNumber': 'MX6200'},
        routerHealth: {'uptimeInSeconds': 3600},
        firmwareUpdate: {'firmwareUpdateStatus': 'UpToDate'},
        meshNodes: [
          MeshNodeInfo(deviceId: 'router', name: 'Router', isController: true),
          MeshNodeInfo(
            deviceId: 'sat-1',
            name: 'Living Room',
            isController: false,
            backhaulType: 'Wireless',
            backhaulRssi: -55,
            backhaulSpeedMbps: 350,
          ),
        ],
        clients: [],
      );
      await tester.pumpWidget(_buildTab(state));
      await tester.pumpAndSettle();
      expect(find.textContaining('350 Mbps'), findsAtLeast(1));
    });
  });

  group('MyNetworkTab — WiFi Overview', () {
    testWidgets('shows WiFi Overview section', (tester) async {
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      expect(find.text('WiFi Overview'), findsOneWidget);
    });
  });

  group('MyNetworkTab — kit components', () {
    Finder settingCardWith(String text) => find.ancestor(
        of: find.textContaining(text), matching: find.byType(AppSettingCard));

    testWidgets('uptime warning is an AppSettingCard with the default border',
        (tester) async {
      await tester.pumpWidget(_buildTab(_highUptimeState()));
      await tester.pumpAndSettle();
      final card = settingCardWith('restart may help');
      expect(card, findsOneWidget);
      expect(tester.widget<AppSettingCard>(card).borderColor, isNull);
      expect(tester.widget<AppSettingCard>(card).leading, isNotNull);
    });

    testWidgets('weak node advice is an AppSettingCard', (tester) async {
      await tester.pumpWidget(_buildTab(_meshState()));
      await tester.pumpAndSettle();
      expect(settingCardWith('weak connection to your router'), findsOneWidget);
    });

    testWidgets('child nodes are AppListCard rows', (tester) async {
      await tester.pumpWidget(_buildTab(_meshState()));
      await tester.pumpAndSettle();
      for (final name in ['Living Room', 'Bedroom', 'Office']) {
        expect(find.widgetWithText(AppListCard, name), findsAtLeast(1),
            reason: name);
      }
    });

    testWidgets('crowded 2.4 GHz advice is an AppSettingCard', (tester) async {
      await tester.pumpWidget(_buildTab(InstantVerifyPivotState(
        phase: PivotLoadPhase.complete,
        browserTestStep: 'complete',
        wanStatus: const {'wanStatus': 'Connected'},
        clients: [
          for (var i = 0; i < 4; i++)
            DiagnosticClient(
                macAddress: '00:00:00:00:00:0$i',
                band: '2.4GHz',
                isWireless: true),
        ],
      )));
      await tester.pumpAndSettle();
      expect(settingCardWith('slower 2.4 GHz band'), findsOneWidget);
    });

    testWidgets('guest status uses AppStatusLabel', (tester) async {
      await tester.pumpWidget(_buildTab(_guestEnabledState()));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(AppStatusLabel), matching: find.text('On')),
          findsOneWidget);
    });

    testWidgets('desktop lays independent cards out in two columns',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      final grid = tester.widget<MasonryGridView>(find.byType(MasonryGridView));
      expect(
          (grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount)
              .crossAxisCount,
          2);
      final internet = tester.getTopLeft(find.text('Internet Connection'));
      final router = tester.getTopLeft(find.text('Your Router'));
      expect(router.dy, internet.dy);
      expect(router.dx, greaterThan(internet.dx));
    });

    testWidgets('mobile keeps a single column', (tester) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_buildTab(_connectedState()));
      await tester.pumpAndSettle();
      final internet = tester.getTopLeft(find.text('Internet Connection'));
      final router = tester.getTopLeft(find.text('Your Router'));
      expect(router.dy, greaterThan(internet.dy));
    });
  });

  group('MyNetworkTab — Guest Network', () {
    testWidgets('shows guest network status read-only (no toggle)',
        (tester) async {
      await tester.pumpWidget(_buildTab(_guestEnabledState()));
      await tester.pumpAndSettle();
      expect(find.text('Guest Network'), findsOneWidget);
      expect(find.text('3 guest devices connected'), findsOneWidget);
      expect(find.text('On'), findsOneWidget);
      // Read-only by design: this customer tool has no guest on/off control.
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('guest card hidden when disabled', (tester) async {
      await tester.pumpWidget(_buildTab(_guestDisabledState()));
      await tester.pumpAndSettle();
      // When guest network is disabled, the entire card is hidden
      expect(find.text('Guest Network'), findsNothing);
    });
  });
}
