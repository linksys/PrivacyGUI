/// Live's drawer of global functions (#2202): what the app's shell held, which
/// Live draws without — the protection in force, the Menu page's items, Add
/// nodes, Support and Apps, and the account menu. At its width, in every
/// locale.
///
/// ## Why no other suite covers it
///
/// The page sweep's Live case opens nothing. The Menu page's sweep draws the
/// same items as cards, a third of a desktop's grid wide or a phone's whole
/// width, and the top bar's sweep never opens the account menu: here each is
/// a row of a 320px drawer.
///
/// ## The cells
///
/// One surface for each protection with a full list (64), so the state line
/// is as long as it gets: MAC Filtering, and Instant Privacy; and the drawer as
/// a desktop opens it, whose top row holds the pin beside the title and the
/// close button. Every row the
/// drawer can hold is in each: the router onboards nodes, the user is signed
/// in with Apps available, and the LAN has been read, so Instant Safety has
/// its badge. The drawer is [kLiveDrawerWidth] wide at every width Live is
/// drawn at, and its rows are as tall as their text, so one width is all
/// there is; the cell is tall enough to show the whole drawer.
///
/// The rail (#2202, pinned on a desktop): ui_kit's `AppNavigationRail`, icons
/// only, every entry the drawer can hold. In a window as short as a desktop's
/// gets (480 px, where it has to scroll) and a usual one (900 px). It draws no
/// text: each name is a tooltip.
///
/// ## Readable, not just inside the box
///
/// Every label the drawer draws is read whole and unbroken, in every locale.
///
/// ## No allowlist
///
/// New with #2202, so nothing to grandfather: the runner's zero tolerance.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/localization/fallback_font_resolver.dart';
import 'package:privacy_gui/page/apps/providers/apps_capability_provider.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_drawer.dart';
import 'package:privacy_gui/page/local_network/providers/lan_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/providers/auth/_auth.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/provider_overrides/mock_dhcp.dart'
    show FixedLanDataNotifier;
import '../../mocks/provider_overrides/mock_mac_filter.dart'
    show FixedMacFilterDataNotifier;
import '../../mocks/test_data/scenes/dhcp_scene_data.dart' as dhcp;
import '../../util/dashboard/kitchen_sink_overrides.dart';
import '../../util/dashboard/text_readability_probe.dart';
import '../locale_tag.dart';
import '../sweep.dart';

/// Signed in on the router, so the account menu holds its sign-out and the
/// drawer its Apps row.
class _SignedIn extends AuthNotifier {
  @override
  Future<AuthState> build() =>
      Future.value(const AuthState(loginType: LoginType.local));
}

/// A list of 64 MACs, the filter's cap.
final _fullList = [
  for (var i = 0; i < 64; i++)
    '02:00:00:00:00:${i.toRadixString(16).padLeft(2, '0').toUpperCase()}',
];

/// The protection each drawer surface is drawn with, and whether it offers
/// its pin, as on a desktop.
final liveDrawerSurfaces = {
  'drawer.mac_filter': (MacFilterMode.deny, false),
  'drawer.instant_privacy': (MacFilterMode.allow, false),
  'drawer.desktop': (MacFilterMode.deny, true),
};

/// The rail's window heights.
const liveRailHeights = {'rail.short': 480.0, 'rail.tall': 900.0};

class LiveDrawerFamily extends OverflowSurfaceFamily {
  LiveDrawerFamily();

  @override
  String get name => 'live.drawer';

  @override
  List<String> get axisNames => const ['surface'];

  @override
  Iterable<OverflowSweepCell> enumerateCells() => [
        for (final MapEntry(key: surface, value: (mode, canPin))
            in liveDrawerSurfaces.entries)
          for (final locale in AppLocalizations.supportedLocales)
            OverflowSweepCell(
              axes: {'surface': surface},
              locale: locale,
              surfaceSize: const Size(kLiveDrawerWidth, 2000),
              build: () => _host(
                mode,
                locale,
                AppSideSheet(
                  position: SideSheetPosition.left,
                  width: kLiveDrawerWidth,
                  child: LiveDrawer(handlers: _handlers, canPin: canPin),
                ),
              ),
            ),
        for (final MapEntry(key: surface, value: height)
            in liveRailHeights.entries)
          for (final locale in AppLocalizations.supportedLocales)
            OverflowSweepCell(
              axes: {'surface': surface},
              locale: locale,
              surfaceSize: Size(200, height),
              build: () => _host(
                MacFilterMode.deny,
                locale,
                Scaffold(
                  body: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LiveMenuRail(handlers: _handlers, onExpand: () {}),
                      const Expanded(child: SizedBox()),
                    ],
                  ),
                ),
              ),
            ),
      ];

  static final LiveDrawerHandlers _handlers =
      (setInstantPrivacy: (_, __) {}, addNodes: () {});

  Widget _host(MacFilterMode mode, Locale locale, Widget subject) {
    return ProviderScope(
      overrides: [
        ...kitchenSinkOverrides(),
        deviceCapabilitiesProvider.overrideWithValue(DeviceCapabilities(const {
          DeviceCapability.wifiMacFilter,
          DeviceCapability.bleOnboarding,
        })),
        macFilterDataProvider.overrideWith(() => FixedMacFilterDataNotifier(
            MacFilterData(mode: mode, macs: _fullList))),
        lanDataProvider.overrideWith(
            () => FixedLanDataNotifier(LanData(model: dhcp.testLanInfo))),
        authProvider.overrideWith(_SignedIn.new),
        appsCapabilityProvider.overrideWith((ref) => true),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: FallbackFontResolver.withFallbackFont(
          ThemeJsonConfig.defaultConfig().createLightTheme(),
          locale,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child ?? const SizedBox.shrink(),
        ),
        // A drawer in its side sheet, as `openLiveDrawer` shows it; the rail
        // at a window's start.
        home: subject,
      ),
    );
  }

  /// The premise: every row the drawer can hold is in it. Then every label
  /// is read whole and unbroken.
  @override
  Future<void> onCellSettled(
      WidgetTester tester, OverflowSweepCell cell) async {
    final surface = cell.axes['surface']! as String;
    if (surface.startsWith('rail.')) {
      for (final id in [
        'dashboard-live-rail-expand',
        'dashboard-live-rail-account',
        'dashboard-live-rail-protection',
        'dashboard-live-rail-menu-wifi-settings',
        'dashboard-live-rail-add-nodes',
        'dashboard-live-rail-apps',
      ]) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget,
            reason: 'the premise: $id is on the rail');
      }
      expect(
          find.descendant(
              of: find.byType(LiveMenuRail), matching: find.byType(Text)),
          findsNothing,
          reason: 'icons only: each name is a tooltip');
      return;
    }
    if (surface == 'drawer.desktop') {
      expect(find.bySemanticsIdentifier('dashboard-live-drawer-pin'),
          findsOneWidget,
          reason: 'the premise: a desktop\'s drawer offers its pin');
    }
    for (final id in [
      'dashboard-live-protection-state',
      'dashboard-live-protection-instant-privacy',
      'dashboard-live-protection-open-mac-filter',
      'dashboard-live-protection-open-instant-privacy',
      'dashboard-live-drawer-menu-wifi-settings',
      'dashboard-live-drawer-menu-instant-safety',
      'dashboard-live-drawer-menu-instant-privacy',
      'dashboard-live-drawer-menu-network-diagnostics',
      'dashboard-live-drawer-add-nodes',
      'dashboard-live-drawer-support',
      'dashboard-live-drawer-apps',
      'now-general-settings-theme',
      'now-general-text-version',
    ]) {
      expect(find.bySemanticsIdentifier(id), findsOneWidget,
          reason: 'the premise: $id is in the drawer');
    }
    expect(find.byType(AppBadge), findsNWidgets(2),
        reason: 'the premise: Instant Safety and Instant Privacy say whether '
            'they are on');
    expectTextsReadable(
      tester,
      {
        for (final element in find
            .descendant(
                of: find.byType(LiveDrawer), matching: find.byType(Text))
            .evaluate())
          '"${(element.widget as Text).data}"': find.byWidget(element.widget),
      },
      tag: localeTag(cell.locale),
      where: '${cell.axes}',
    );
  }
}
