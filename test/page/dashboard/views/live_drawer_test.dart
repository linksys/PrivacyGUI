import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/components/styled/menus/widgets/app_menu_card.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_entry_gate_provider.dart';
import 'package:privacy_gui/page/dashboard/models/dashboard_style.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_preferences_provider.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_search_bar.dart';
import 'package:privacy_gui/page/dashboard/views/usp_sliver_dashboard_view.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_actions_notifier.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/menu/views/usp_menu_view.dart';
import 'package:privacy_gui/page/wifi_settings/views/usp_wifi_settings_view.dart';
import 'package:privacy_gui/providers/app_settings/app_settings_provider.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_dashboard_page.dart';
import '../../../mocks/provider_overrides/mock_mac_filter.dart'
    show FixedMacFilterDataNotifier, RecordingMacFilterActions;
import '../../../util/settle.dart';

/// Answers yes at once: add nodes may open.
class _OpenGate implements AddNodesEntryGate {
  @override
  Future<bool?> mayOpen() async => true;
}

/// Live's drawer of global functions (#2202): the map's top row opens it, and
/// it holds what the app's shell held — the protection in force, the Menu
/// page's items, Support, Apps and the account menu.
///
/// Pumped as the real dashboard under a GoRouter whose every page the drawer
/// opens is a stand-in that names itself, so a tap is seen to arrive.
void main() {
  const desktop = Size(1280, 900);
  const tablet = Size(800, 1000);
  const phone = Size(400, 900);

  /// The pages the drawer opens, each a line naming it and its tab.
  final pages = [
    for (final name in [
      RouteNamed.uspWifiSettings,
      RouteNamed.uspTopology,
      RouteNamed.uspDeviceList,
      RouteNamed.uspInstantSafety,
      RouteNamed.uspInstantPrivacy,
      RouteNamed.uspAdmin,
      RouteNamed.uspAdvancedSettings,
      RouteNamed.uspStatistics,
      RouteNamed.uspUnifiedDiagnostics,
      RouteNamed.uspSupport,
      RouteNamed.uspApps,
      RouteNamed.addNodes,
    ])
      GoRoute(
        name: name,
        path: '/page-$name',
        builder: (_, state) => Scaffold(
          body: Text('page $name tab=${state.uri.queryParameters['tab']}'),
        ),
      ),
  ];

  const allCapabilities = {
    DeviceCapability.wifiMacFilter,
    DeviceCapability.bleOnboarding,
  };

  late RecordingMacFilterActions filterActions;

  /// Live at [size], the dashboard switched to it as the header does.
  Future<ProviderContainer> pumpLive(
    WidgetTester tester, {
    Size size = desktop,
    Set<DeviceCapability> capabilities = allCapabilities,
    MacFilterData filter =
        const MacFilterData(mode: MacFilterMode.disabled, macs: []),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    filterActions = RecordingMacFilterActions();
    await tester.pumpWidget(pageSurfaceHost(
      view: const Scaffold(body: UspSliverDashboardView()),
      locale: const Locale('en'),
      overrides: [
        ...dashboardPageOverrides(),
        deviceCapabilitiesProvider
            .overrideWithValue(DeviceCapabilities(capabilities)),
        macFilterDataProvider
            .overrideWith(() => FixedMacFilterDataNotifier(filter)),
        macFilterActionsProvider.overrideWith(() => filterActions),
        addNodesEntryGateProvider.overrideWithValue(_OpenGate()),
      ],
      extraRoutes: pages,
    ));
    await settleIgnoringAnimations(tester);
    final container = ProviderScope.containerOf(
        tester.element(find.byType(UspSliverDashboardView)));
    await container
        .read(uspLayoutPreferencesProvider.notifier)
        .setStyle(DashboardStyle.live);
    await settleIgnoringAnimations(tester);
    return container;
  }

  Finder byId(String id) => find.bySemanticsIdentifier(id);
  Finder drawer() => byId('dashboard-live-drawer');

  Future<void> openDrawer(WidgetTester tester) async {
    await tester.tap(byId('dashboard-live-drawer-open'));
    await settleIgnoringAnimations(tester);
  }

  Future<void> tapInDrawer(WidgetTester tester, String id) async {
    await tester.ensureVisible(byId(id));
    await settleIgnoringAnimations(tester);
    await tester.tap(byId(id));
    await settleIgnoringAnimations(tester);
  }

  /// The identifiers of the Menu page's items, in the drawer's order.
  List<String> drawerMenuRows(WidgetTester tester) => [
        for (final tile in tester.widgetList<AppListTile>(
            find.descendant(of: drawer(), matching: find.byType(AppListTile))))
          if (tile.identifier case final id?
              when id.startsWith('dashboard-live-drawer-menu-'))
            id.substring('dashboard-live-drawer-'.length),
      ];

  void testLive(String description, Future<void> Function(WidgetTester) body) {
    testWidgets(description, (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await body(tester);
      } finally {
        handle.dispose();
      }
    });
  }

  group('the map\'s top row', () {
    // The title where it leaves the search its room: not on a phone, whose
    // drawer has it at its top.
    for (final (name, size, title) in [
      ('desktop', desktop, true),
      ('tablet', tablet, true),
      ('phone', phone, false),
    ]) {
      testLive(
          'leads with the drawer\'s button${title ? ' and the title' : ''}, '
          'and has no protection button ($name)', (tester) async {
        await pumpLive(tester, size: size);

        expect(byId('dashboard-live-drawer-open'), findsOneWidget);
        expect(find.text('Linksys Now'), title ? findsOneWidget : findsNothing);
        expect(byId('dashboard-live-search'), findsOneWidget);
        expect(byId('dashboard-live-protection'), findsNothing,
            reason: 'the protection is in the drawer now');
        if (title) {
          expect(
              tester.getSize(byId('dashboard-live-search')).width +
                  tester.getSize(byId('dashboard-live-filter')).width,
              greaterThanOrEqualTo(
                  LiveMapSearch.minBarBesideTitle - AppSpacing.sm),
              reason: 'beside the title, the bar keeps its room');
        }
      });

      testLive('the button opens the drawer from the left ($name)',
          (tester) async {
        await pumpLive(tester, size: size);
        expect(drawer(), findsNothing);

        await openDrawer(tester);

        expect(drawer(), findsOneWidget);
        final sheet = tester.widget<AppSideSheet>(
            find.ancestor(of: drawer(), matching: find.byType(AppSideSheet)));
        expect(sheet.position, SideSheetPosition.left);
        expect(sheet.displayMode, SideSheetDisplayMode.overlay,
            reason: 'over the map, with a scrim');
      });
    }
  });

  group('the drawer', () {
    testLive(
        'holds the protection, the Menu page\'s items, Add nodes, '
        'Support and the account menu', (tester) async {
      await pumpLive(tester);
      await openDrawer(tester);

      for (final id in [
        'dashboard-live-protection-state',
        'dashboard-live-protection-instant-privacy',
        'dashboard-live-protection-open-mac-filter',
        'dashboard-live-protection-open-instant-privacy',
        'dashboard-live-drawer-add-nodes',
        'dashboard-live-drawer-support',
        'now-general-settings-theme',
        'now-general-text-version',
      ]) {
        expect(
            find.descendant(of: drawer(), matching: byId(id)), findsOneWidget,
            reason: id);
      }
      expect(drawerMenuRows(tester), isNotEmpty);
    });

    testLive('lists the Menu page\'s items, in its order', (tester) async {
      // The Menu page first, on the same fixture, for what it lists.
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(pageSurfaceHost(
        view: const UspMenuView(),
        locale: const Locale('en'),
        overrides: [
          ...dashboardPageOverrides(),
          deviceCapabilitiesProvider
              .overrideWithValue(DeviceCapabilities(allCapabilities)),
          macFilterDataProvider.overrideWith(() => FixedMacFilterDataNotifier(
              const MacFilterData(mode: MacFilterMode.disabled, macs: []))),
        ],
      ));
      await settleIgnoringAnimations(tester);
      final menuPage = [
        for (final card
            in tester.widgetList<AppMenuCard>(find.byType(AppMenuCard)))
          card.identifier!,
      ];
      expect(menuPage, contains('menu-instant-privacy'),
          reason: 'the premise: the gated item is listed');

      // A scope of its own: the page's goes first.
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpLive(tester);
      await openDrawer(tester);

      expect(drawerMenuRows(tester), menuPage);
    });

    testLive('without the filter, holds no protection', (tester) async {
      await pumpLive(tester, capabilities: const {});
      await openDrawer(tester);

      expect(byId('dashboard-live-protection-state'), findsNothing);
      expect(byId('dashboard-live-drawer-add-nodes'), findsNothing,
          reason: 'nor Add nodes, where the router does not onboard');
      expect(byId('dashboard-live-drawer-support'), findsOneWidget,
          reason: 'the premise: the drawer is open');
    });

    testLive('Escape closes it', (tester) async {
      await pumpLive(tester);
      await openDrawer(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settleIgnoringAnimations(tester);

      expect(drawer(), findsNothing);
    });

    testLive('a tap outside it closes it', (tester) async {
      await pumpLive(tester);
      await openDrawer(tester);

      await tester.tapAt(const Offset(1000, 450));
      await settleIgnoringAnimations(tester);

      expect(drawer(), findsNothing);
    });

    testLive('its close button closes it', (tester) async {
      await pumpLive(tester);
      await openDrawer(tester);

      await tapInDrawer(tester, 'dashboard-live-drawer-close');

      expect(drawer(), findsNothing);
    });

    for (final (item, page) in [
      ('menu-wifi-settings', RouteNamed.uspWifiSettings),
      ('menu-topology', RouteNamed.uspTopology),
      ('menu-devices', RouteNamed.uspDeviceList),
      ('menu-instant-safety', RouteNamed.uspInstantSafety),
      ('menu-instant-privacy', RouteNamed.uspInstantPrivacy),
      ('menu-administration', RouteNamed.uspAdmin),
      ('menu-advanced-settings', RouteNamed.uspAdvancedSettings),
      ('menu-statistics', RouteNamed.uspStatistics),
      ('menu-network-diagnostics', RouteNamed.uspUnifiedDiagnostics),
      ('support', RouteNamed.uspSupport),
      ('add-nodes', RouteNamed.addNodes),
    ]) {
      testLive('$item opens its page, and closes the drawer', (tester) async {
        await pumpLive(tester);
        await openDrawer(tester);

        await tapInDrawer(tester, 'dashboard-live-drawer-$item');

        expect(find.text('page $page tab=null'), findsOneWidget);
        expect(drawer(), findsNothing);
      });
    }

    testLive('a theme picked in it is applied, and the drawer stays',
        (tester) async {
      final container = await pumpLive(tester);
      expect(
          container.read(appSettingsProvider).themeMode, isNot(ThemeMode.dark),
          reason: 'the premise');
      await openDrawer(tester);

      await tapInDrawer(tester, 'now-general-settings-theme');
      await tester.tap(find.text('Dark Mode'));
      await settleIgnoringAnimations(tester);

      expect(container.read(appSettingsProvider).themeMode, ThemeMode.dark);
      expect(drawer(), findsOneWidget);
    });
  });

  // What the protection popup did (#2180, decisions 4 and 5), from the drawer.
  group('the protection', () {
    testLive('MAC Filtering opens Wi‑Fi Settings on its tab', (tester) async {
      await pumpLive(tester);
      await openDrawer(tester);

      await tapInDrawer(tester, 'dashboard-live-protection-open-mac-filter');

      expect(
          find.text('page ${RouteNamed.uspWifiSettings} '
              'tab=${UspWifiSettingsView.macFilterTab}'),
          findsOneWidget);
    });

    testLive('Instant Privacy opens its page', (tester) async {
      await pumpLive(tester);
      await openDrawer(tester);

      await tapInDrawer(
          tester, 'dashboard-live-protection-open-instant-privacy');

      expect(find.text('page ${RouteNamed.uspInstantPrivacy} tab=null'),
          findsOneWidget);
    });

    testLive('the switch closes the drawer and asks, from Live',
        (tester) async {
      await pumpLive(tester);
      await openDrawer(tester);

      await tapInDrawer(tester, 'dashboard-live-protection-instant-privacy');

      expect(drawer(), findsNothing);
      expect(find.text('Turn on Instant-Privacy?'), findsOneWidget);
    });
  });
}
