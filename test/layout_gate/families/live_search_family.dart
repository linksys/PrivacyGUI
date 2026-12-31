/// Live's search on the map, the filter it opens and the list a search makes
/// (#2153): the search field with its filter button, the filter's popup, and
/// the search results; and, below a desktop, the one-line summary a tap on the
/// map shows (#2145). Each at the two widths it is drawn at, in every locale.
///
/// ## Why no other suite covers it
///
/// The page sweep's Live case pumps the page and neither types nor opens the
/// popup, so it draws no result list and no filter. The popup holds the device
/// list's desktop filter, which the device list draws only at desktop widths
/// in a card a third of the grid wide; here it is a popup on a phone too.
///
/// The filter is swept with two dimensions set, so the button carries its
/// count and the popup shows picked chips beside unpicked ones.
///
/// ## The top row (#2202)
///
/// The shell's top bar is gone from Live, and the map's top row leads with
/// the drawer's button and the product's title, the title only where it
/// leaves the bar [LiveMapSearch.minBarBesideTitle]. The row is swept whole,
/// as [LiveMapSearch] lays it out, at the four rooms Live gives it: the
/// narrowest desktop's map (906px less the 400px column and the margins,
/// 474px), the narrowest tablet's with the cards button at its end (569px),
/// the narrowest tablet's beside its panel ([liveNarrowestMapSearch], 177px)
/// and the narrowest phone's (288px). The first two draw the title, the last
/// two leave it out.
///
/// ## Two widths each
///
/// The bar and the results, on the map since 2026-12-23: as wide as they get,
/// [LiveMapSearch.maxWidth], and as narrow, [liveNarrowestMapSearch] — the
/// narrowest tablet with its panel up, which leaves the map 201px. A phone
/// leaves more: 296px at the narrowest the product supports, less the cards
/// button beside the filter. The popup: its own width, 360px, and 288px, the
/// narrowest phone less its margins.
///
/// The summary: [LiveMapSearch.maxWidth], the tablet's bar at its widest, and
/// [livePhoneSummaryWidth], the narrowest phone's sheet less its header's
/// padding. Both with the tablet's close button, so the phone's cell is the
/// narrower than any phone draws it.
///
/// ## Readable, not just inside the box
///
/// A chip ends in an ellipsis, so a label too long for its box *fits* and the
/// overflow verdict is green over a word cut in half. Each cell therefore also
/// reads every label it draws as whole and unbroken, in every locale.
///
/// The summary's two lines are cut where they do not fit, by design: a line,
/// not the details. So what is read there is that each is an
/// `AppOverflowText`, whose tooltip shows the whole line once it is cut.
///
/// All but one: the search field's hint, which is cut where the field is
/// narrow, as the device list's is (Austin, 2026-12-21). A hint is not content:
/// the field works the same with it cut. Decided for the field in the panel,
/// where on the narrowest phone it was cut in 18 languages, English among
/// them; the device list's own field cuts it in three there (fr, el, id). It
/// stands for the field on the map, which is narrower still on a tablet with
/// its panel up.
///
/// ## No allowlist
///
/// New with #2153, so nothing to grandfather: the runner's zero tolerance.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/localization/fallback_font_resolver.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_pane.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_drawer.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_pick_summary.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_search_bar.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_provider.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/devices/views/components/usp_device_filter_panel.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_items.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/provider_overrides/mock_mac_filter.dart'
    show FixedMacFilterDataNotifier;
import '../../mocks/test_data/scenes/cards_scene_data.dart';
import '../../util/dashboard/kitchen_sink_overrides.dart';
import '../../util/dashboard/text_readability_probe.dart';
import '../locale_tag.dart';
import '../sweep.dart';

/// The map's search on the narrowest tablet, 601px, with the panel up: what
/// the panel's 400px and the search's margins leave of it. 177px.
const liveNarrowestMapSearch = 601 - kLiveCardColumnWidth - 2 * AppSpacing.md;

/// The phone's pick summary on the narrowest phone, 320 px: the sheet's
/// width less its header's padding. 304 px.
const livePhoneSummaryWidth = 320 - 2 * AppSpacing.sm;

/// The map's top row on the narrowest desktop: 906px less the card column and
/// the margins. 474px.
const liveNarrowestDesktopRow = 906 - kLiveCardColumnWidth - 2 * AppSpacing.md;

/// The map's top row on the narrowest tablet with its panel shut: 601px less
/// the margins, the cards button at its end. 569px.
const liveNarrowestTabletRow = 601 - 2 * AppSpacing.md;

/// The map's top row on the narrowest phone: 320px less the margins. 288px.
const liveNarrowestPhoneRow = 320 - 2 * AppSpacing.md;

/// The rows that draw the title, and the one with the cards button.
const _rowsWithTitle = {'row.desktop', 'row.tablet'};
const _rowsWithCards = {'row.tablet'};

/// Each surface's widths. See the library header.
const liveSearchWidths = {
  'row.desktop': [liveNarrowestDesktopRow],
  'row.tablet': [liveNarrowestTabletRow],
  'row.panel': [liveNarrowestMapSearch],
  'row.phone': [liveNarrowestPhoneRow],
  'bar': [LiveMapSearch.maxWidth, liveNarrowestMapSearch],
  'results': [LiveMapSearch.maxWidth, liveNarrowestMapSearch],
  'filter': [LiveFilterButton.popupWidth, 288.0],
  'summary': [LiveMapSearch.maxWidth, livePhoneSummaryWidth],
};

class LiveSearchFamily extends OverflowSurfaceFamily {
  LiveSearchFamily();

  @override
  String get name => 'live.search';

  @override
  List<String> get axisNames => const ['surface', 'px'];

  final _topology = UspTopologyBuilder.buildFromMeshNetwork(
    meshNetwork: testMeshNetwork,
    info: testSystemInfo,
  );

  /// The item with the most to say in a summary: the longest name and line.
  late final _summaryNode = _topology.nodes.reduce((a, b) =>
      a.name.length + (a.extra?.length ?? 0) >=
              b.name.length + (b.extra?.length ?? 0)
          ? a
          : b);

  @override
  Iterable<OverflowSweepCell> enumerateCells() => [
        for (final MapEntry(key: surface, value: widths)
            in liveSearchWidths.entries)
          for (final px in widths)
            for (final locale in AppLocalizations.supportedLocales)
              OverflowSweepCell(
                axes: {'surface': surface, 'px': px.toStringAsFixed(0)},
                locale: locale,
                surfaceSize: Size(px, 1600),
                build: () => _host(surface, px, locale),
              ),
      ];

  Widget _host(String surface, double width, Locale locale) {
    final Widget subject = switch (surface) {
      'bar' => LiveSearchBar(query: ValueNotifier(''), onSubmitted: () {}),
      // As Live builds it, with the cards button where the tablet has it.
      _ when surface.startsWith('row.') => SizedBox(
          height: 200,
          child: LiveMapSearch(
            query: ValueNotifier(''),
            onSubmitted: () {},
            results: const [],
            onPick: (_) {},
            menu: LiveDrawerButton(onTap: () {}),
            title: 'Linksys Now',
            atEnd: _rowsWithCards.contains(surface)
                ? AppIconButton(
                    icon: const Icon(Icons.view_agenda_outlined),
                    identifier: 'dashboard-live-open-cards',
                    onTap: () {},
                  )
                : null,
          ),
        ),
      'filter' => const LiveFilterPopup(),
      'summary' =>
        LivePickSummary(node: _summaryNode, onOpen: () {}, onClose: () {}),
      // Each node as Live hands it to its search (LiveTopoApi.find).
      _ => Builder(
          builder: (context) => LiveSearchResults(
            results: [
              for (final node in _topology.nodes)
                if (liveTopoEntryOf(context, node) case final entry?) entry,
            ],
            onPick: (_) {},
          ),
        ),
    };
    return ProviderScope(
      overrides: [
        ...kitchenSinkOverrides(),
        // On firmware with the MAC filter, whose protection was a button
        // beside the filter's (#2180) and is in the drawer since #2202.
        deviceCapabilitiesProvider.overrideWithValue(
            DeviceCapabilities(const {DeviceCapability.wifiMacFilter})),
        macFilterDataProvider.overrideWith(() => FixedMacFilterDataNotifier(
            const MacFilterData(mode: MacFilterMode.disabled, macs: []))),
        // Two dimensions set: see the library header.
        deviceFilterConfigProvider.overrideWith((ref) => DeviceFilterNotifier(
              ref,
            )
              ..setConnections({ConnectionType.wifi})
              ..setSsidNames({'HomeNetwork'})),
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
              child: SizedBox(width: width, child: subject),
            ),
          ),
        ),
      ),
    );
  }

  /// The premise, then the two questions an overflow cannot answer.
  ///
  /// The premise: what the cell is named for is in the tree. The bar has its
  /// field and the filter button with its count; the popup has the status and
  /// the picked SSID; the list has a row for every item on the map.
  ///
  /// Then every label is read whole and unbroken.
  @override
  Future<void> onCellSettled(
      WidgetTester tester, OverflowSweepCell cell) async {
    final Finder texts;
    final surface = cell.axes['surface']! as String;
    if (surface == 'bar' || surface.startsWith('row.')) {
      expect(find.byType(AppTextField), findsOneWidget);
      expect(find.byType(LiveFilterButton), findsOneWidget);
      expect(
          find.bySemanticsIdentifier('dashboard-live-protection'), findsNothing,
          reason: 'the protection is in the drawer (#2202)');
      expect(find.text('2'), findsOneWidget,
          reason: 'the button counts the two dimensions set');
      if (surface.startsWith('row.')) {
        expect(find.bySemanticsIdentifier('dashboard-live-drawer-open'),
            findsOneWidget);
        expect(find.text('Linksys Now'),
            _rowsWithTitle.contains(surface) ? findsOneWidget : findsNothing,
            reason: 'the title where it leaves the bar its room');
      }
      // The hint is the one label not read: see the library header.
      final hint = find
          .descendant(
              of: find.byType(AppTextField), matching: find.byType(Text))
          .evaluate()
          .map((e) => e.widget)
          .toSet();
      texts = find.descendant(
        of: find.byType(surface == 'bar' ? LiveSearchBar : LiveMapSearch),
        matching: find.byWidgetPredicate((w) => w is Text && !hint.contains(w)),
      );
    } else if (cell.axes['surface'] == 'filter') {
      expect(find.byType(UspDeviceStatusChips), findsOneWidget);
      expect(find.text('HomeNetwork'), findsOneWidget,
          reason: 'the picked SSID is among the chips');
      texts = find.descendant(
          of: find.byType(LiveFilterPopup), matching: find.byType(Text));
    } else if (cell.axes['surface'] == 'summary') {
      expect(find.text(_summaryNode.name), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget,
          reason: 'a tappable line ends in a chevron');
      expect(find.byIcon(Icons.close), findsOneWidget);
      // A line cut is cut with its whole text a tooltip away.
      for (final element in find
          .descendant(
              of: find.byType(LivePickSummary), matching: find.byType(Text))
          .evaluate()) {
        final text = find.byWidget(element.widget);
        expect(find.ancestor(of: text, matching: find.byType(AppOverflowText)),
            findsOneWidget,
            reason: '${cell.axes} ${localeTag(cell.locale)}: '
                '"${(element.widget as Text).data}" is not an AppOverflowText');
      }
      return;
    } else {
      expect(find.byType(AppListTile), findsNWidgets(_topology.nodes.length));
      texts = find.descendant(
          of: find.byType(AppListTile), matching: find.byType(Text));
    }
    expectTextsReadable(
      tester,
      {
        for (final element in texts.evaluate())
          '"${(element.widget as Text).data}"': find.byWidget(element.widget),
      },
      tag: localeTag(cell.locale),
      where: '${cell.axes}',
    );
  }
}
