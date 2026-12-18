import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/constants/pref_key.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/dashboard/models/dashboard_style.dart';
import 'package:privacy_gui/page/dashboard/models/usp_dashboard_preset.dart';
import 'package:privacy_gui/page/dashboard/models/usp_layout_preferences.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_preferences_provider.dart';
import 'package:privacy_gui/page/dashboard/views/dialogs/first_run_preset_flow.dart';
import 'package:privacy_gui/page/dashboard/views/dialogs/preset_selection_dialog.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The preferences, without the store or the grid behind them: the first-run
/// flow is tested for what it asks of them, and the provider's own tests cover
/// what they then do.
class _RecordingPreferences extends UspLayoutPreferencesNotifier {
  @override
  UspLayoutPreferences build() => const UspLayoutPreferences();

  @override
  Future<void> selectPreset(UspDashboardPreset preset) async =>
      state = state.withPreset(preset);

  @override
  Future<void> setStyle(DashboardStyle style) async =>
      state = state.withStyle(style);
}

/// Widget tests for the dashboard style picker, covering #1492: the `remote`
/// preset exists only for Remote Assistance, which *forces* it, and it was
/// nonetheless offered as the fifth card to local users — the one mode that can
/// select it is the one mode it is not for.
///
/// The picker's contents had no widget test at all before this file; the only
/// thing that pumped it was the `preset_dialog` golden interaction
/// (`test/golden_test/page/dashboard/localizations/usp_dashboard_view_test.dart`),
/// and a golden cannot assert *absence* — a missing card just shifts pixels that
/// the baseline is then regenerated to accept.
///
/// Deliberately untagged. `run_tests.sh:74` sets
/// `BASE_EXCLUDE_TAGS="golden||loc||ui"` and both CI test jobs go through that
/// script, so tagging this `ui` — as the neighbouring
/// `wifi_channel_dialog_test.dart` does — would make it gate nothing.
void main() {
  /// Every preset the dialog is expected to offer, in declaration order.
  const offered = <UspDashboardPreset>[
    UspDashboardPreset.essential,
    UspDashboardPreset.standard,
    UspDashboardPreset.professional,
    UspDashboardPreset.monitoring,
  ];

  UspDashboardPreset? result;
  bool completed = false;

  setUp(() {
    result = null;
    completed = false;
  });

  Widget host({UspDashboardPreset? currentPreset}) {
    final themeConfig = ThemeJsonConfig.defaultConfig();
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: themeConfig.createLightTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showPresetSelectionDialog(
                  context,
                  currentPreset: currentPreset,
                );
                completed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openDialog(
    WidgetTester tester, {
    UspDashboardPreset? currentPreset,
  }) async {
    // A tall view: the dialog is scrollable, and an off-screen card is still in
    // the tree, so height does not change any assertion here — it only keeps
    // the default 800px surface from clipping cards out of a hit test.
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(host(currentPreset: currentPreset));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// `find.bySemanticsIdentifier` needs the semantics tree, and the handle has
  /// to be disposed *inside* the test body: `_endOfTestVerifications` runs
  /// before `addTearDown` callbacks, so a leaked handle throws its own failure
  /// and masks whatever the test was actually asserting. `finally` keeps that
  /// true when an `expect` throws.
  void testDialog(
      String description, Future<void> Function(WidgetTester) body) {
    testWidgets(description, (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await body(tester);
      } finally {
        handle.dispose();
      }
    });
  }

  group('showPresetSelectionDialog', () {
    // Epic #1474 acceptance 2, and the red→green half of #1492: this fails on
    // `UspDashboardPreset.values` and passes on `.selectable`.
    testDialog('does not offer the remote preset', (tester) async {
      await openDialog(tester);

      expect(find.bySemanticsIdentifier('preset-remote'), findsNothing);
      expect(find.text('Remote Support'), findsNothing);
    });

    testDialog('offers every other preset', (tester) async {
      await openDialog(tester);

      for (final preset in offered) {
        expect(
          find.bySemanticsIdentifier('preset-${preset.name}'),
          findsOneWidget,
          reason: '${preset.name} must stay offered',
        );
      }
      // The count is asserted as well as the membership, so a preset that is
      // added to the enum but not to `offered` fails here rather than silently
      // going untested.
      expect(
        find.bySemanticsIdentifier(RegExp(r'^preset-(?!cancel|apply)')),
        findsNWidgets(offered.length),
      );
    });

    testDialog('applying returns the tapped preset', (tester) async {
      await openDialog(tester);

      await tester.tap(find.bySemanticsIdentifier('preset-monitoring'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('preset-apply'));
      await tester.pumpAndSettle();

      expect(completed, isTrue);
      expect(result, UspDashboardPreset.monitoring);
    });

    // The documented consequence of filtering the rendered list but not
    // `currentPreset` (#1492: "do not add fallback logic for it"). A local user
    // who persisted `remote` before the fix keeps a working 8-card layout and
    // simply sees nothing highlighted — so Apply stays enabled and still pops
    // `remote`, which is what RA's forced-preset path relies on.
    testDialog(
        'a non-offered currentPreset highlights nothing and still '
        'round-trips through Apply', (tester) async {
      await openDialog(tester, currentPreset: UspDashboardPreset.remote);

      expect(find.bySemanticsIdentifier('preset-remote'), findsNothing);
      // The highlight is the check icon `_PresetCard` renders only when
      // `isSelected`, so counting it asserts the rendered state rather than the
      // semantics flag behind it.
      expect(find.byIcon(Icons.check_circle), findsNothing);

      await tester.tap(find.bySemanticsIdentifier('preset-apply'));
      await tester.pumpAndSettle();

      expect(result, UspDashboardPreset.remote);
    });

    testDialog('cancelling returns null', (tester) async {
      await openDialog(tester, currentPreset: UspDashboardPreset.standard);

      // The positive counterpart of the highlight assertion above: an *offered*
      // currentPreset does highlight, so "nothing highlighted" there is the
      // filter's consequence and not a broken initial state.
      expect(find.byIcon(Icons.check_circle), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('preset-cancel'));
      await tester.pumpAndSettle();

      expect(completed, isTrue);
      expect(result, isNull);
    });

    // #2145: Live is offered on the first run only. From the settings panel
    // the user is already looking at the dashboard and switches it in the
    // header bar.
    testDialog('opened from settings, it has no Live switch', (tester) async {
      await openDialog(tester, currentPreset: UspDashboardPreset.standard);

      expect(find.bySemanticsIdentifier('dashboard-live-style-switch'),
          findsNothing);
    });
  });

  group('first run (#2145)', () {
    late ProviderContainer container;

    Future<void> openFirstRun(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({pUspPresetDialogSeen: false});
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      container = ProviderContainer(overrides: [
        uspLayoutPreferencesProvider.overrideWith(_RecordingPreferences.new),
      ]);
      addTearDown(container.dispose);

      final themeConfig = ThemeJsonConfig.defaultConfig();
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: themeConfig.createLightTheme(),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    await runFirstRunPresetFlow(context, ref);
                    completed = true;
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> apply(WidgetTester tester) async {
      await tester.tap(find.bySemanticsIdentifier('preset-monitoring'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('preset-apply'));
      await tester.pumpAndSettle();
    }

    testDialog('applying with Live switched on shows the dashboard as Live',
        (tester) async {
      await openFirstRun(tester);

      // The switch itself: the identifier sits on the whole row, and the
      // row's centre is its label, which does not toggle anything.
      await tester.tap(find.descendant(
        of: find.bySemanticsIdentifier('dashboard-live-style-switch'),
        matching: find.byType(AppSwitch),
      ));
      await tester.pumpAndSettle();
      await apply(tester);

      expect(completed, isTrue);
      final prefs = container.read(uspLayoutPreferencesProvider);
      expect(prefs.selectedPreset, UspDashboardPreset.monitoring);
      expect(prefs.style, DashboardStyle.live);
    });

    testDialog('applying with it left off keeps the grid', (tester) async {
      await openFirstRun(tester);

      expect(find.bySemanticsIdentifier('dashboard-live-style-switch'),
          findsOneWidget,
          reason: 'the first run offers Live');
      await apply(tester);

      final prefs = container.read(uspLayoutPreferencesProvider);
      expect(prefs.selectedPreset, UspDashboardPreset.monitoring);
      expect(prefs.style, DashboardStyle.grid,
          reason: 'Live is offered, not the default');
    });
  });
}
