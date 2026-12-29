/// Live's MAC filter surfaces (#2180, criterion 8): the protection popup, the
/// confirmations Block, Unblock and the Instant Privacy switch ask, and a
/// pick's actions in the top row, which took the map's own menus' place
/// (Austin, 2026-12-29). Each at the widths it is drawn at, in every locale. The button itself sits in the search bar, which `live.search`
/// sweeps with it.
///
/// ## Why no other suite covers it
///
/// The page sweep's Live case opens nothing, and `live.search` measures the
/// bar, the filter and the results. Nothing else draws these: the popup and
/// the menu are Live's own, and the confirmations are written for Live.
///
/// ## The cells
///
/// - **popup**: in MAC Filtering and in Instant Privacy, each with a full
///   list (64), so the state line is as long as it gets. At its own width,
///   360 px, and at 288 px, the narrowest phone less its margins.
/// - **confirm**: Block with every line it can have (the last allowed device
///   under Instant Privacy, on a private MAC, with a long name); Unblock that
///   turns MAC Filtering off; Instant Privacy on over MAC Filtering, with
///   devices online and with none; Instant Privacy off. Each opened by its own
///   flow, as the map's menu and the popup open them, on a 320 px screen, the
///   narrowest the product supports, and a 906 px one, the narrowest desktop.
/// - **actions**: the router's, which has the most: Add nodes, Blink, Reboot
///   and Factory Reset, beside a pick's way back. In the panel's top row,
///   368 px, and in the phone's handle row at 320 px, where they share the
///   row with the handle's label, the one text in it.
///
/// ## Readable, not just inside the box
///
/// Every label each cell draws is read whole and unbroken, in every locale.
///
/// ## No allowlist
///
/// New with #2180, so nothing to grandfather: the runner's zero tolerance.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/localization/fallback_font_resolver.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_protection_button.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/views/instant_privacy_switch_flow.dart';
import 'package:privacy_gui/page/mac_filter/views/mac_filter_block_flow.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_pane.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_item_actions.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/provider_overrides/mock_devices.dart'
    show FixedDevicesDataNotifier;
import '../../mocks/provider_overrides/mock_mac_filter.dart'
    show FixedMacFilterDataNotifier;
import '../../mocks/provider_overrides/mock_node_light.dart'
    show FixedNodeLightDataNotifier;
import '../../mocks/test_data/scenes/cards_scene_data.dart';
import '../../util/dashboard/kitchen_sink_overrides.dart';
import '../../util/dashboard/text_readability_probe.dart';
import '../locale_tag.dart';
import '../sweep.dart';

/// A Wi‑Fi MAC with its locally administered bit set: a private address, so
/// the Block confirmation carries its warning about one.
const _privateMac = 'AA:BB:CC:DD:EE:02';

/// A list of 64 MACs, the filter's cap, none of them [_privateMac].
final _fullList = [
  for (var i = 0; i < 64; i++)
    '02:00:00:00:00:${i.toRadixString(16).padLeft(2, '0').toUpperCase()}',
];

const _off = MacFilterData(mode: MacFilterMode.disabled, macs: []);

/// Each surface's two widths. See the library header.
const liveProtectionWidths = {
  'popup.mac_filter': [LiveProtectionButton.popupWidth, 288.0],
  'popup.instant_privacy': [LiveProtectionButton.popupWidth, 288.0],
  'confirm.block': [320.0, 906.0],
  'confirm.unblock': [320.0, 906.0],
  'confirm.instant_privacy_on': [320.0, 906.0],
  'confirm.instant_privacy_on_none': [320.0, 906.0],
  'confirm.instant_privacy_off': [320.0, 906.0],
  'actions.panel': [368.0],
  'actions.handle': [320.0],
};

class LiveProtectionFamily extends OverflowSurfaceFamily {
  LiveProtectionFamily();

  @override
  String get name => 'live.protection';

  @override
  List<String> get axisNames => const ['surface', 'px'];

  /// The fixture's router with a DataElements MAC, which its light's row is
  /// keyed by: the fixture's own has none, so it could not blink, and its row
  /// would be measured one action short.
  static final _mesh = testMeshNetwork.copyWith(
    master: testMeshNetwork.master.copyWith(dataElementsId: _routerMac),
  );
  static const _routerMac = 'AA:00:00:00:00:01';

  final _topology = UspTopologyBuilder.buildFromMeshNetwork(
    meshNetwork: _mesh,
    info: testSystemInfo,
  );

  /// The longest name the fixture's devices carry: the confirmations put it
  /// in their title and in each of their lines. A name is the user's, so a
  /// made-up one longer than any line would measure the name, not the
  /// language.
  late final String _longName = testMeshNetwork.master.connectedClients
      .map((d) => d.displayName)
      .reduce((a, b) => a.length >= b.length ? a : b);

  @override
  Iterable<OverflowSweepCell> enumerateCells() => [
        for (final MapEntry(key: surface, value: widths)
            in liveProtectionWidths.entries)
          for (final px in widths)
            for (final locale in AppLocalizations.supportedLocales)
              OverflowSweepCell(
                axes: {'surface': surface, 'px': px.toStringAsFixed(0)},
                locale: locale,
                surfaceSize: Size(px, 1600),
                build: () => _host(surface, px, locale),
              ),
      ];

  Widget _subject(String surface, double width) {
    if (surface.startsWith('popup.')) {
      return SizedBox(
        width: width,
        child: LiveProtectionPopup(
          filter: MacFilterData(
            mode: surface == 'popup.mac_filter'
                ? MacFilterMode.deny
                : MacFilterMode.allow,
            macs: _fullList,
          ),
          onInstantPrivacy: (_) {},
          onOpenMacFilter: () {},
          onOpenInstantPrivacy: () {},
        ),
      );
    }
    if (surface.startsWith('actions.')) {
      final router = _topology.nodes.firstWhere(TopologySlots.isMeshNode);
      final actions = LiveItemActions(
        node: router,
        handlers: (
          runNodeAction: (_, __) {},
          removeNode: (_) {},
          addNodes: () {},
          block: (_, __, ___, ____) {},
        ),
      );
      final back = LiveBackButton(selection: ValueNotifier(router));
      if (surface == 'actions.panel') {
        return SizedBox(
          width: width,
          child: Row(children: [back, AppGap.sm(), const Spacer(), actions]),
        );
      }
      return SizedBox(
        width: width,
        height: 600,
        child: Builder(
          builder: (context) => AppPersistentBottomSheet(
            controller: AppSheetController(),
            detents: const [
              AppSheetDetent.peek,
              AppSheetDetent.half,
              AppSheetDetent.full,
            ],
            handleIdentifier: 'probe-live-handle',
            handleLabel: loc(context).dashboardCards,
            handleLeading: back,
            handleTrailing: actions,
            builder: (context, scrollController) =>
                ListView(controller: scrollController),
          ),
        ),
      );
    }
    // A confirmation, opened by its own flow once the host is up.
    return _OpensOnFirstFrame(
      open: (context, ref) => switch (surface) {
        'confirm.block' => confirmAndApplyMacFilterBlock(
            context,
            ref,
            mac: _privateMac,
            name: _longName,
            action: MacFilterBlockAction.block,
            // Instant Privacy's last allowed device: every line there is.
            filter: const MacFilterData(
                mode: MacFilterMode.allow, macs: [_privateMac]),
          ),
        'confirm.unblock' => confirmAndApplyMacFilterBlock(
            context,
            ref,
            mac: _privateMac,
            name: _longName,
            action: MacFilterBlockAction.unblock,
            // The last on MAC Filtering's list: Unblock turns it off.
            filter: const MacFilterData(
                mode: MacFilterMode.deny, macs: [_privateMac]),
          ),
        'confirm.instant_privacy_on' => confirmAndSetInstantPrivacy(
            context,
            ref,
            on: true,
            filter: const MacFilterData(
                mode: MacFilterMode.deny, macs: [_privateMac]),
            onlineWifiMacs: _fullList,
          ),
        'confirm.instant_privacy_on_none' => confirmAndSetInstantPrivacy(
            context,
            ref,
            on: true,
            filter: const MacFilterData(
                mode: MacFilterMode.deny, macs: [_privateMac]),
            onlineWifiMacs: const [],
          ),
        _ => confirmAndSetInstantPrivacy(
            context,
            ref,
            on: false,
            filter: MacFilterData(mode: MacFilterMode.allow, macs: _fullList),
            onlineWifiMacs: const [],
          ),
      },
    );
  }

  Widget _host(String surface, double width, Locale locale) {
    return ProviderScope(
      overrides: [
        ...kitchenSinkOverrides(),
        deviceCapabilitiesProvider.overrideWithValue(
            DeviceCapabilities(const {DeviceCapability.wifiMacFilter})),
        devicesDataProvider.overrideWith(
            () => FixedDevicesDataNotifier(DevicesData(meshNetwork: _mesh))),
        // The router's light can blink, so its row holds every action.
        nodeLightDataProvider.overrideWith(() => FixedNodeLightDataNotifier(
              NodeLightsUIModel(identifyLights: [
                LedRowKey(kind: LedRowKind.identify, alMac: _routerMac),
              ]),
            )),
        macFilterDataProvider
            .overrideWith(() => FixedMacFilterDataNotifier(_off)),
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
        home: Scaffold(
          body: SingleChildScrollView(
            child: Align(
              alignment: Alignment.topLeft,
              child: _subject(surface, width),
            ),
          ),
        ),
      ),
    );
  }

  /// The premise, then every label read whole and unbroken.
  ///
  /// The premise: what the cell is named for is on screen. The popup shows
  /// its state and the switch; a confirmation is open; a menu, once opened,
  /// shows its item.
  @override
  Future<void> onCellSettled(
      WidgetTester tester, OverflowSweepCell cell) async {
    final surface = cell.axes['surface']! as String;
    final Finder scope;
    if (surface.startsWith('popup.')) {
      expect(find.bySemanticsIdentifier('dashboard-live-protection-state'),
          findsOneWidget);
      expect(
          find.bySemanticsIdentifier(
              'dashboard-live-protection-instant-privacy'),
          findsOneWidget);
      scope = find.byType(LiveProtectionPopup);
    } else if (surface.startsWith('actions.')) {
      for (final action in [
        'add-nodes',
        'blink',
        'reboot',
        'factory-reset',
      ]) {
        expect(find.bySemanticsIdentifier('dashboard-live-action-$action'),
            findsOneWidget,
            reason: 'the premise: the router\'s $action is in the row');
      }
      expect(find.bySemanticsIdentifier('dashboard-live-back'), findsOneWidget);
      // The panel's row holds no text; the handle's holds its label.
      scope = surface == 'actions.handle'
          ? find.byType(AppPersistentBottomSheet)
          : find.byType(LiveItemActions);
    } else {
      expect(find.byType(AppDialog), findsOneWidget,
          reason: 'the premise: the confirmation is open');
      scope = find.byType(AppDialog);
    }
    expectTextsReadable(
      tester,
      {
        for (final element in find
            .descendant(of: scope, matching: find.byType(Text))
            .evaluate())
          '"${(element.widget as Text).data}"': find.byWidget(element.widget),
      },
      tag: localeTag(cell.locale),
      where: '${cell.axes}',
    );
  }
}

/// Opens [open] once its first frame is up, from a context that stays, as the
/// map's owner does for a menu's confirmation.
class _OpensOnFirstFrame extends ConsumerStatefulWidget {
  const _OpensOnFirstFrame({required this.open});

  final Future<void> Function(BuildContext context, WidgetRef ref) open;

  @override
  ConsumerState<_OpensOnFirstFrame> createState() => _OpensOnFirstFrameState();
}

class _OpensOnFirstFrameState extends ConsumerState<_OpensOnFirstFrame> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.open(context, ref);
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox(height: 1);
}
