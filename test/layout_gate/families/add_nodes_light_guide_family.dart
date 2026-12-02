/// The sweep family for the add-nodes light guide (linksys/PrivacyGUI#2022):
/// the dialog behind "My light is a different color" on the add-nodes intro.
///
/// A dialog, so neither the card nor the page families render it: the page
/// sweep's `add_nodes` cases measure other phases of that page, and no page
/// case opens a dialog. Its axes are the two its layout turns on: the screen, which bounds the
/// dialog's width, and the locale, which sets the length of eight labels, eight
/// descriptions and two reset steps. The longest of those are the German
/// compound words and the Finnish ones, which is where a mid-word break would
/// show first.
///
/// Each cell pumps the real intro — [AddNodesView] in its ready phase, in
/// [pageSurfaceHost], the tree the page sweep measures it in — and opens the
/// guide by tapping the real link. So one cell measures the link where it sits
/// as well as the dialog it opens: the link is new on that screen, and its
/// label is among the longest in some locales.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/add_nodes/views/add_nodes_view.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_light_guide_dialog.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_phase_content.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/provider_overrides/mock_add_nodes.dart';
import '../../mocks/test_data/scenes/add_nodes_scene_data.dart';
import '../../util/dashboard/text_readability_probe.dart';
import '../collector.dart';
import '../locale_tag.dart';
import '../sweep.dart';
import 'page_surface_family.dart';

/// The screens the guide is measured on: the product's narrowest supported
/// screen, where the dialog is at its narrowest, and a desktop one, where it is
/// at its widest.
const kLightGuideScreenWidths = <double>[320, 1280];

const _screenHeight = 900.0;

const kLightGuideCloseId = 'add-nodes-light-guide-close';

Finder _buttonWithId(String identifier) => find.byWidgetPredicate(
      (w) => w is AppButton && w.identifier == identifier,
      description: "AppButton(identifier: '$identifier')",
    );

/// The intro's link: a link in text, so its paragraph is the one under the
/// page that reads as the dialog's title. The dialog sits in the overlay, not
/// under the page, so this finds the link alone even with the guide open.
Finder _link(AppLocalizations l) => find.descendant(
      of: find.byType(AddNodesPhaseContent),
      matching: find.text(l.addNodesLightDifferentColor, findRichText: true),
    );

/// The host: the add-nodes intro, with its link to the guide.
Widget lightGuideHost(Locale locale) => pageSurfaceHost(
      view: const AddNodesView(),
      locale: locale,
      overrides: addNodesOverrides(addNodesReadyState),
    );

/// Opens the guide from the intro's link and checks it is there to be measured.
///
/// Taps the link's first glyph, not its paragraph's centre. Only the text is
/// the link, and a label that wraps fills the column, so on a narrow screen
/// the centre can fall past the end of a short last line. The first glyph is
/// the label in every locale, right-to-left included.
Future<void> openLightGuide(WidgetTester tester, Locale locale) async {
  final paragraph = tester.paragraphOf(_link(lookupAppLocalizations(locale)));
  final firstGlyph = paragraph
      .getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 1))
      .first
      .toRect()
      .center;
  await tester.tapAt(paragraph.localToGlobal(firstGlyph));
  await settleIgnoringAnimations(tester);
  expect(find.byType(AppDialog), findsOneWidget,
      reason: 'the link must open the guide, or nothing below measures it');
}

/// Every string the guide shows, by what it is, plus the link that opens it.
Map<String, Finder> lightGuideTexts(AppLocalizations l) => {
      'link': _link(l),
      'title': find.descendant(
          of: find.byType(AppDialog),
          matching: find.text(l.addNodesLightDifferentColor)),
      // The lights as the guide lists them, so a light added there is measured
      // here without a second list to keep in step.
      for (final (i, (label, description))
          in addNodesLightGuideLights(l).indexed) ...{
        'light.$i': find.text(label),
        'light.$i.desc': find.text(description),
      },
      'reset.title': find.text(l.addNodesLightResetTitle),
      'reset.step1': find.text(l.addNodesLightResetStep1),
      'reset.step2': find.text(l.addNodesLightResetStep2),
      'close': find.descendant(
          of: _buttonWithId(kLightGuideCloseId),
          matching: find.byType(RichText)),
    };

class AddNodesLightGuideFamily extends OverflowSurfaceFamily {
  const AddNodesLightGuideFamily();

  @override
  String get name => 'dialog.add_nodes_light_guide';

  @override
  List<String> get axisNames => const ['screen_px'];

  @override
  Iterable<OverflowSweepCell> enumerateCells() => [
        for (final width in kLightGuideScreenWidths)
          for (final locale in AppLocalizations.supportedLocales)
            OverflowSweepCell(
              axes: {'screen_px': width.toStringAsFixed(0)},
              locale: locale,
              surfaceSize: Size(width, _screenHeight),
              build: () => lightGuideHost(locale),
            ),
      ];

  /// Opens the guide — inside the collector, so its overflow is this cell's —
  /// and asks the two questions an overflow cannot answer: was any text cut
  /// (an `AppButton` ellipsises its own label, so a too-long label *fits*), and
  /// was a word broken in two.
  @override
  Future<void> onCellSettled(
      WidgetTester tester, OverflowSweepCell cell) async {
    await openLightGuide(tester, cell.locale);
    final tag = localeTag(cell.locale);
    final l = lookupAppLocalizations(cell.locale);

    expectTextsReadable(tester, lightGuideTexts(l),
        tag: tag, where: '${cell.axes}');
  }
}
