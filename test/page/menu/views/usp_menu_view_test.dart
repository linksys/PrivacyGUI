import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/components/styled/menus/widgets/app_menu_card.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/menu/views/usp_menu_view.dart';
import 'package:privacy_gui/page/models/menu_badge.dart';
import 'package:privacy_gui/page/_shared/mode/remote_surface.dart';
import 'package:privacy_gui/page/_shared/mode/surface_strategy_provider.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/topology/models/node_reset_cleanup_state.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_add_nodes.dart';
import '../../../mocks/provider_overrides/mock_mac_filter.dart';
import '../../../mocks/provider_overrides/mock_menu.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/scenes/dhcp_scene_data.dart' as dhcp;
import '../../../mocks/test_data/firmware_update_test_data.dart';
import '../../../util/app_test_fonts.dart';

/// The menu's entries onto the shared MAC filter (#1636).
///
/// Only Instant Privacy has a card: MAC Filtering is a tab of Wi-Fi Settings,
/// and its capability gate (#1635) lives on that page.
///
/// The Instant Privacy badge reads the device's applied mode, and Instant
/// Privacy is on only in `Allow` — MAC Filter's `Deny` must read as Off. It reads
/// the session-wide MAC filter (`macFilterDataProvider`), which the router keeps
/// current by pushing a mode change, the hardware privacy switch's too (#1755).
///
/// **Untagged on purpose** so `run_tests.sh` runs it.
void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

  Future<void> pumpMenu(WidgetTester tester, String key,
      {required DeviceCapabilities capabilities,
      MacFilterMode mode = MacFilterMode.disabled,
      List<Override> extra = const []}) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(KeyedSubtree(
      key: ValueKey(key),
      child: pageSurfaceHost(
        view: const UspMenuView(),
        locale: const Locale('en'),
        overrides: [
          ...menuOverrides(lanInfo: dhcp.testLanInfo, privacyMode: mode),
          deviceCapabilitiesProvider.overrideWithValue(capabilities),
          ...extra,
        ],
      ),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Finder card(String id) =>
      find.byWidgetPredicate((w) => w is AppMenuCard && w.identifier == id);

  testWidgets('there is no MAC Filtering card — it is a Wi-Fi Settings tab',
      (tester) async {
    await pumpMenu(tester, 'no-mf-card',
        capabilities:
            DeviceCapabilities(const {DeviceCapability.wifiMacFilter}));

    expect(card('menu-mac-filter'), findsNothing,
        reason: 'even on firmware that serves the filter (#1636)');
    expect(card('menu-wifi-settings'), findsOneWidget);
  });

  // Instant Privacy is the shared MAC filter in Allow mode, so on firmware without
  // the filter (#1635) it has nothing to read or write: the card must go, and the
  // menu must not build its provider — which fetches on build, fails there
  // ("Required fields missing", measured on 2.0.2.26091900), and would read Off.
  group('Instant Privacy card', () {
    testWidgets('hidden when the device lacks the filter, and never fetched',
        (tester) async {
      final privacy = _CountingPrivacy();
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(pageSurfaceHost(
        view: const UspMenuView(),
        locale: const Locale('en'),
        overrides: [
          ...menuOverrides(
              lanInfo: dhcp.testLanInfo, privacyMode: MacFilterMode.disabled),
          macFilterDataProvider.overrideWith(() => privacy),
          deviceCapabilitiesProvider
              .overrideWithValue(DeviceCapabilities.empty),
        ],
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(card('menu-instant-privacy'), findsNothing);
      expect(card('menu-wifi-settings'), findsOneWidget,
          reason: 'only the gated card leaves');
      expect(privacy.builds, 0,
          reason: 'building it fetches the filter the device does not have');
    });

    testWidgets('shown when it has it', (tester) async {
      await pumpMenu(tester, 'ip-card-on',
          capabilities:
              DeviceCapabilities(const {DeviceCapability.wifiMacFilter}));

      expect(card('menu-instant-privacy'), findsOneWidget);
    });
  });

  group('Instant Privacy badge', () {
    for (final (mode, badge) in [
      (MacFilterMode.allow, MenuBadge.on),
      (MacFilterMode.deny, MenuBadge.off),
      (MacFilterMode.disabled, MenuBadge.off),
    ]) {
      testWidgets('${mode.name} reads ${badge.label}', (tester) async {
        await pumpMenu(tester, 'badge-${mode.name}',
            capabilities:
                DeviceCapabilities(const {DeviceCapability.wifiMacFilter}),
            mode: mode);

        expect(
            find.descendant(
                of: card('menu-instant-privacy'),
                matching: find.text(badge.label)),
            findsOneWidget);
      });
    }

    Finder badgeText(String label) => find.descendant(
        of: card('menu-instant-privacy'), matching: find.text(label));

    // The switch moved while the menu was open: the push re-read the filter,
    // and the badge follows without a reload.
    testWidgets('follows a pushed mode change without a reload',
        (tester) async {
      final privacy = FixedMacFilterDataNotifier(
          const MacFilterData(mode: MacFilterMode.disabled, macs: []));
      await pumpMenu(tester, 'badge-push',
          capabilities:
              DeviceCapabilities(const {DeviceCapability.wifiMacFilter}),
          extra: [macFilterDataProvider.overrideWith(() => privacy)]);
      expect(badgeText(MenuBadge.off.label), findsOneWidget);

      privacy.push(const MacFilterData(
          mode: MacFilterMode.allow, macs: ['AA:BB:CC:DD:EE:01']));
      await tester.pump();

      expect(badgeText(MenuBadge.on.label), findsOneWidget);
      expect(badgeText(MenuBadge.off.label), findsNothing);
    });

    testWidgets('shows no badge while the filter is still being read',
        (tester) async {
      await pumpMenu(tester, 'badge-loading',
          capabilities:
              DeviceCapabilities(const {DeviceCapability.wifiMacFilter}),
          extra: [macFilterDataProvider.overrideWith(_NeverReadMacFilter.new)]);

      expect(card('menu-instant-privacy'), findsOneWidget);
      expect(badgeText(MenuBadge.on.label), findsNothing);
      expect(badgeText(MenuBadge.off.label), findsNothing);
    });

    // A failed read does not know the mode, so it claims neither On nor Off:
    // no badge, as while loading and as the Instant Safety badge beside it.
    testWidgets('shows no badge when the read failed', (tester) async {
      await pumpMenu(tester, 'badge-error',
          capabilities:
              DeviceCapabilities(const {DeviceCapability.wifiMacFilter}),
          extra: [macFilterDataProvider.overrideWith(_FailedMacFilter.new)]);

      expect(card('menu-instant-privacy'), findsOneWidget);
      expect(badgeText(MenuBadge.on.label), findsNothing);
      expect(badgeText(MenuBadge.off.label), findsNothing);
    });
  });

  group('UspMenuView - Add nodes in the page menu (#2017)', () {
    FirmwareAutoUpdateUIModel fwup(
            FirmwareAutoUpdateStatus status, String raw) =>
        FirmwareUpdateTestData.autoUpdateModel(status: status, rawState: raw);

    /// The Menu page on a desktop screen, with an add-nodes page to land on.
    Future<void> pumpWithEntry(
      WidgetTester tester, {
      DeviceCapabilities? capabilities,
      List<Override> extra = const [],
      FirmwareAutoUpdateUIModel? firmware,
      Size size = const Size(1200, 2400),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(pageSurfaceHost(
        view: const UspMenuView(),
        locale: const Locale('en'),
        overrides: [
          ...menuOverrides(
              lanInfo: dhcp.testLanInfo, privacyMode: MacFilterMode.disabled),
          deviceCapabilitiesProvider.overrideWithValue(capabilities ??
              DeviceCapabilities(const {DeviceCapability.bleOnboarding})),
          addNodesFwupReading(
              firmware ?? fwup(FirmwareAutoUpdateStatus.idle, '0')),
          ...extra,
        ],
        extraRoutes: [
          LinksysRoute(
            path: '/test-add-nodes',
            name: RouteNamed.addNodes,
            builder: (context, state) =>
                const Scaffold(body: Text('add nodes page')),
          ),
        ],
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Finder entry() => find.bySemanticsIdentifier('menu-add-nodes');

    testWidgets(
        'offers Add nodes, under My Network, on a router that can onboard',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithEntry(tester);

      expect(entry(), findsOneWidget);
      expect(find.text('My Network'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
        'on a phone, Add nodes sits beside the Menu title, with no second '
        'bar for a page menu', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithEntry(tester, size: const Size(360, 800));

      expect(entry(), findsOneWidget);
      expect(find.text('My Network'), findsNothing,
          reason: 'a page menu on a phone becomes a bar of its own');
      final title = tester.getRect(find.text('Menu').last);
      final button = tester.getRect(entry());
      expect(button.center.dy, closeTo(title.center.dy, 12),
          reason: 'on the title row');
      expect(button.left, greaterThan(title.right));

      await tester.tap(entry());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('add nodes page'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('offers nothing on a router without the onboarding API',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithEntry(tester,
          capabilities:
              DeviceCapabilities(const {DeviceCapability.wifiMacFilter}));

      expect(entry(), findsNothing);
      expect(find.text('My Network'), findsNothing);
      handle.dispose();
    });

    testWidgets('offers nothing under Remote Assistance', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithEntry(tester, extra: [
        surfaceStrategyProvider.overrideWithValue(const RemoteSurface()),
      ]);

      expect(entry(), findsNothing);
      handle.dispose();
    });

    testWidgets('opens add nodes when the router is not updating',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithEntry(tester);

      await tester.tap(entry());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('add nodes page'), findsOneWidget);
      handle.dispose();
    });

    // #2117: a node the cleanup just reset is unconfigured again, and a scan
    // could add it back.
    testWidgets('while a reset cleanup runs, says why and opens nothing',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithEntry(tester,
          extra: resetCleanupOverrides(
              const ResetCleanupState(phase: ResetCleanupPhase.waiting)));

      await tester.tap(entry());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('add nodes page'), findsNothing);
      expect(
          find.text('Nodes are being reset and removed. Add nodes once that '
              'has finished.'),
          findsOneWidget);
      handle.dispose();
    });

    testWidgets(
        'while the router updates its firmware, says why and opens nothing '
        '(REQ-17)', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithEntry(tester,
          firmware: fwup(FirmwareAutoUpdateStatus.installing, '4'));

      await tester.tap(entry());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('add nodes page'), findsNothing);
      expect(
          find.text('Your router is updating its firmware. Add nodes after '
              'it restarts. If you still see this after that, restart your '
              'router.'),
          findsOneWidget);
      handle.dispose();
    });
  });
}

/// Counts `build()` calls — the provider fetches on build, so a build is a fetch.
class _CountingPrivacy extends FixedMacFilterDataNotifier {
  _CountingPrivacy()
      : super(const MacFilterData(mode: MacFilterMode.disabled, macs: []));

  int builds = 0;

  @override
  Future<MacFilterData> build() {
    builds++;
    return super.build();
  }
}

/// A read that has not answered yet.
class _NeverReadMacFilter extends MacFilterDataNotifier {
  @override
  Future<MacFilterData> build() => Completer<MacFilterData>().future;
}

/// A read that failed.
class _FailedMacFilter extends MacFilterDataNotifier {
  @override
  Future<MacFilterData> build() async =>
      throw const UnexpectedError(detail: 'read failed');
}
