/// The top of Live's panel and the list a search makes (#2153): the search
/// field and the chip row, and the search results, at the two widths the panel
/// is drawn at, in every locale.
///
/// ## Why no other suite covers it
///
/// The page sweep's Live case pumps the page and does not type, so it draws
/// the chip row with no tags and never draws a result list. The chip row's
/// width is set by its labels — a derived mark's word in each language with
/// its count, and the user's own tag names, which no translation bounds — so
/// this family gives it the longest the user could type: a single word that
/// will not break, `Kinderzimmer-Tablets-und-Spielkonsolen`.
///
/// ## Two widths
///
/// The same two the card column family uses: 368px, the desktop column and
/// the tablet drawer less their padding, and 288px, the phone's sheet at the
/// narrowest phone the product supports.
///
/// ## Readable, not just inside the box
///
/// A chip is one line that ends in an ellipsis, so a label too long for its
/// chip *fits* and the overflow verdict is green over a word cut in half. Each
/// cell therefore also reads every label it draws — chip and result row — as
/// whole and unbroken, in every locale.
///
/// All but one. The longest tag is the user's text, and no width holds every
/// name a user can type, so for it the ellipsis is the degradation and the
/// overflow verdict is the only one asked. Measured when this was written: at
/// 288px its chip grants the label 216px and the label needs 288px, so it is
/// cut — and the count after the name is cut with it, because the count is in
/// the same string. At 368px it fits. Every derived mark's label fits at both
/// widths in all 26 locales.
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
import 'package:privacy_gui/page/dashboard/models/live_tags.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_marks_bar.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/test_data/scenes/cards_scene_data.dart';
import '../../util/dashboard/kitchen_sink_overrides.dart';
import '../../util/dashboard/text_readability_probe.dart';
import '../locale_tag.dart';
import '../sweep.dart';

/// The longest tag the chip row is swept with: one word that will not break.
const kLiveMarksLongestTag = 'Kinderzimmer-Tablets-und-Spielkonsolen';

/// The tags the chip row is swept with: the longest single word a user might
/// type, a phrase, and a short one. The first carries two devices, so its chip
/// counts something.
LiveTagsState liveMarksSweepTags() {
  final macs = [
    for (final device in testMeshNetwork.allClients.take(2))
      device.mac.toUpperCase(),
  ];
  return LiveTagsState(
    tags: const [
      LiveTag(id: 'tag-1', name: kLiveMarksLongestTag),
      LiveTag(id: 'tag-2', name: "Children's tablets and phones"),
      LiveTag(id: 'tag-3', name: 'Work'),
    ],
    devices: {'tag-1': macs.toSet()},
  );
}

/// The two widths. See the library header.
const liveMarksWidths = [368.0, 288.0];

class LiveMarksFamily extends OverflowSurfaceFamily {
  LiveMarksFamily();

  @override
  String get name => 'live.marks';

  @override
  List<String> get axisNames => const ['surface', 'px'];

  final _topology = UspTopologyBuilder.buildFromMeshNetwork(
    meshNetwork: testMeshNetwork,
    info: testSystemInfo,
  );

  @override
  Iterable<OverflowSweepCell> enumerateCells() => [
        for (final surface in const ['bar', 'results'])
          for (final px in liveMarksWidths)
            for (final locale in AppLocalizations.supportedLocales)
              OverflowSweepCell(
                axes: {'surface': surface, 'px': px.toStringAsFixed(0)},
                locale: locale,
                surfaceSize: Size(px, 1600),
                build: () => _host(surface, px, locale),
              ),
      ];

  Widget _host(String surface, double width, Locale locale) {
    SharedPreferences.setMockInitialValues({
      'live_tags_${testSystemInfo.serialNumber}':
          liveMarksSweepTags().toJsonString(),
    });
    final Widget subject = surface == 'bar'
        ? LiveMarksBar(
            query: ValueNotifier(''),
            topology: () => _topology,
            onSubmitted: () {},
          )
        : LiveSearchResults(
            results: _topology.nodes,
            onPick: (_) {},
            scrolls: false,
          );
    return ProviderScope(
      overrides: kitchenSinkOverrides(),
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
  /// The premise: what the cell is named for is in the tree. The chip row has
  /// its tags, the long one among them, once they have loaded; the list has a
  /// row for every item on the map.
  ///
  /// Then every label is read whole and unbroken (see the library header for
  /// the one that is not).
  @override
  Future<void> onCellSettled(
      WidgetTester tester, OverflowSweepCell cell) async {
    final Finder texts;
    if (cell.axes['surface'] == 'bar') {
      expect(find.byType(AppChipGroup), findsOneWidget);
      expect(find.textContaining(kLiveMarksLongestTag), findsOneWidget,
          reason: 'the longest tag name is what this cell stresses');
      texts = find.descendant(
          of: find.byType(AppChipGroup), matching: find.byType(Text));
    } else {
      expect(find.byType(AppListTile), findsNWidgets(_topology.nodes.length));
      texts = find.descendant(
          of: find.byType(AppListTile), matching: find.byType(Text));
    }
    expectTextsReadable(
      tester,
      {
        for (final element in texts.evaluate())
          if (!((element.widget as Text).data ?? '')
              .startsWith(kLiveMarksLongestTag))
            '"${(element.widget as Text).data}"': find.byWidget(element.widget),
      },
      tag: localeTag(cell.locale),
      where: '${cell.axes}',
    );
  }
}
