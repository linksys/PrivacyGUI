/// The top of Live's panel, the filter it opens and the list a search makes
/// (#2153): the search field with its filter button, the filter's popup, and
/// the search results, each at the two widths it is drawn at, in every locale.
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
/// ## Two widths each
///
/// The bar and the results: 368px, the desktop column and the tablet drawer
/// less their padding, and 288px, the phone's sheet at the narrowest phone the
/// product supports — the same two the card column family uses. The popup:
/// its own width, 360px, and 288px, the narrowest phone less its margins.
///
/// ## Readable, not just inside the box
///
/// A chip ends in an ellipsis, so a label too long for its box *fits* and the
/// overflow verdict is green over a word cut in half. Each cell therefore also
/// reads every label it draws as whole and unbroken, in every locale.
///
/// All but one: the search field's hint, which is cut where the field is
/// narrow, as the device list's is (Austin, 2026-12-21). A hint is not content:
/// the field works the same with it cut. Measured when this was decided, the
/// filter button beside the field leaves the hint 174px on the narrowest phone
/// (320px), where it is cut in 18 languages, English among them; on a 360px
/// phone in four (de, el, id, pl); from 390px in none. The device list's own
/// field, with the whole row, cuts it in three on a 320px phone (fr, el, id)
/// and in none from 360px.
///
/// ## No allowlist
///
/// New with #2153, so nothing to grandfather: the runner's zero tolerance.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/localization/fallback_font_resolver.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_search_bar.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_provider.dart';
import 'package:privacy_gui/page/devices/views/components/usp_device_filter_panel.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/test_data/scenes/cards_scene_data.dart';
import '../../util/dashboard/kitchen_sink_overrides.dart';
import '../../util/dashboard/text_readability_probe.dart';
import '../locale_tag.dart';
import '../sweep.dart';

/// Each surface's two widths. See the library header.
const liveSearchWidths = {
  'bar': [368.0, 288.0],
  'results': [368.0, 288.0],
  'filter': [LiveFilterButton.popupWidth, 288.0],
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
      'filter' => const LiveFilterPopup(),
      _ => LiveSearchResults(
          results: _topology.nodes,
          onPick: (_) {},
          scrolls: false,
        ),
    };
    return ProviderScope(
      overrides: [
        ...kitchenSinkOverrides(),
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
    if (cell.axes['surface'] == 'bar') {
      expect(find.byType(AppTextField), findsOneWidget);
      expect(find.byType(LiveFilterButton), findsOneWidget);
      expect(find.text('2'), findsOneWidget,
          reason: 'the button counts the two dimensions set');
      // The hint is the one label not read: see the library header.
      final hint = find
          .descendant(
              of: find.byType(AppTextField), matching: find.byType(Text))
          .evaluate()
          .map((e) => e.widget)
          .toSet();
      texts = find.descendant(
        of: find.byType(LiveSearchBar),
        matching: find.byWidgetPredicate((w) => w is Text && !hint.contains(w)),
      );
    } else if (cell.axes['surface'] == 'filter') {
      expect(find.byType(UspDeviceStatusChips), findsOneWidget);
      expect(find.text('HomeNetwork'), findsOneWidget,
          reason: 'the picked SSID is among the chips');
      texts = find.descendant(
          of: find.byType(LiveFilterPopup), matching: find.byType(Text));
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
