/// The sweep family for `NightModeDialog` — the network-wide node light
/// setting the router's node detail page opens (linksys/PrivacyGUI#1900).
///
/// A dialog, so no page sweep renders it. Its axes are the screen it is shown
/// on, which bounds the dialog's width, and the locale, which sets the length
/// of the three choices, their descriptions, the two hour pickers' labels and
/// the notes under them. Each cell opens the dialog at its tallest: Night mode
/// on a schedule written elsewhere, so the replace note shows, with both
/// pickers on one hour, so the error under the second shows too.
///
/// The dialog is opened from a button inside [pageSurfaceHost], the same
/// theme/locale/router tree a real page is measured in.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/views/night_mode_dialog.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../util/dashboard/text_readability_probe.dart';
import '../collector.dart';
import '../locale_tag.dart';
import '../sweep.dart';
import 'page_surface_family.dart';

/// The product's narrowest supported screen, where the dialog is narrowest,
/// and a desktop one, where it is widest.
const kNightModeDialogScreenWidths = <double>[320, 1280];

const _screenHeight = 1200.0;

const kOpenNightModeDialogKey = Key('open_night_mode_dialog');

/// The host: an empty page with one button that opens the dialog on a
/// schedule it cannot show as one window.
Widget nightModeDialogHost(Locale locale) => pageSurfaceHost(
      view: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              key: kOpenNightModeDialogKey,
              onPressed: () => showAppDialog<bool>(
                context: context,
                builder: (_) => NightModeDialog(
                  initial: const NightModeSetting.unrepresentable(),
                  onSave: (_) async {},
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      locale: locale,
    );

/// Opens the dialog and puts both pickers on one hour, checking it is there
/// to be measured.
Future<void> openNightModeDialog(WidgetTester tester) async {
  await tester.tap(find.byKey(kOpenNightModeDialogKey));
  await settleIgnoringAnimations(tester);
  expect(find.byType(NightModeDialog), findsOneWidget,
      reason: 'the button must open the dialog, or nothing below measures it');
  tester
      .widget<AppDropdown<int>>(find.byWidgetPredicate(
          (w) => w is AppDropdown<int> && w.identifier == 'node-light-on-at'))
      .onChanged!(NightModeWindow.byDefault.startHour);
  await settleIgnoringAnimations(tester);
}

class NightModeDialogFamily extends OverflowSurfaceFamily {
  const NightModeDialogFamily();

  @override
  String get name => 'dialog.night_mode';

  @override
  List<String> get axisNames => const ['screen_px'];

  @override
  Iterable<OverflowSweepCell> enumerateCells() => [
        for (final width in kNightModeDialogScreenWidths)
          for (final locale in AppLocalizations.supportedLocales)
            OverflowSweepCell(
              axes: {'screen_px': width.toStringAsFixed(0)},
              locale: locale,
              surfaceSize: Size(width, _screenHeight),
              build: () => nightModeDialogHost(locale),
            ),
      ];

  /// Opens the dialog inside the collector, so its overflow is this cell's,
  /// and asks what an overflow cannot: was any text cut (a button or a label
  /// that ellipsises its own text fits), and was a word broken in two.
  @override
  Future<void> onCellSettled(
      WidgetTester tester, OverflowSweepCell cell) async {
    await openNightModeDialog(tester);
    final tag = localeTag(cell.locale);
    final l = lookupAppLocalizations(cell.locale);

    final texts = <String, Finder>{
      'title': find.text(l.nodeLightTitle),
      'applies to all': find.text(l.nodeLightAppliesToAll),
      'always on': find.text(l.nodeLightAlwaysOn),
      'always on description': find.text(l.nodeLightAlwaysOnDesc),
      'always off': find.text(l.nodeLightAlwaysOff),
      'always off description': find.text(l.nodeLightAlwaysOffDesc),
      'night mode': find.text(l.nodeLightNightMode),
      'night mode description': find.text(l.nodeLightNightModeDesc),
      'turn off at': find.text(l.nodeLightTurnOffAt),
      'turn on at': find.text(l.nodeLightTurnOnAt),
      'same hours': find.text(l.nodeLightSameHours),
      'router time': find.text(l.nodeLightRouterTime),
      'schedule elsewhere': find.text(l.nodeLightScheduleElsewhere),
      for (final id in const ['node-light-cancel', 'node-light-save'])
        id: find.descendant(
            of: find
                .byWidgetPredicate((w) => w is AppButton && w.identifier == id),
            matching: find.byType(RichText)),
    };
    for (final MapEntry(key: what, value: finder) in texts.entries) {
      expect(finder, findsOneWidget, reason: '$tag: $what not found');
      final paragraph = tester.paragraphOf(finder);
      final numbers = 'granted ${paragraph.size.width.toStringAsFixed(1)}px, '
          'widest token ${tester.widestTokenWidth(finder).toStringAsFixed(1)}px, '
          'whole string ${paragraph.getMaxIntrinsicWidth(double.infinity).toStringAsFixed(1)}px';
      expect(tester.isTextClipped(finder), isFalse,
          reason: '$tag ${cell.axes}: $what is cut off — $numbers');
      if (!kLocalesWithoutWordSpaces.contains(tag)) {
        expect(tester.hasSplitToken(finder), isFalse,
            reason: '$tag ${cell.axes}: $what broken mid-word — $numbers');
      }
    }
  }
}
