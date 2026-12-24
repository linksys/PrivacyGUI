// #2161: the in-app AI assistant is removed, and its mascot toolbar button with it.
//
// AC6 asks for two things at once, and this file holds both:
//   1. the toolbar no longer offers the AI assistant — neither as a button nor as
//      an action a caller could still route;
//   2. Print, Theme Studio and FAQ are still there, and each still reaches the
//      handler it reached on base (`HealthDialogProvider._handleToolbarAction`):
//      print → `onPrintReport`, theme studio → `onOpenThemeStudio`, FAQ → the
//      `faq_categories` dialog on the controller.
//
// It pumps the toolbar where production mounts it — inside the health dashboard
// `HealthDialogProvider.getInitialDialog()` builds — rather than a bare
// `MascotToolbar`, so the handler wiring is the real one and not a test double's.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/dashboard/mascot/health/health_dimension.dart';
import 'package:privacy_gui/page/dashboard/mascot/health/health_score.dart';
import 'package:privacy_gui/page/dashboard/mascot/health/system_health_provider.dart';
import 'package:privacy_gui/page/dashboard/mascot/health_dialog_provider.dart';
import 'package:privacy_gui/page/dashboard/mascot/widgets/mascot_toolbar.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../../mocks/test_data/firewall_test_data.dart';
import '../../../../mocks/test_data/system_health_test_data.dart';

class _FixedHealth extends SystemHealthNotifier {
  @override
  Future<SystemHealthState> build() async => SystemHealthState(
        scores: {
          for (final type in HealthDimensionType.values)
            type: HealthScore(
              dimension: type,
              score: 100,
              evaluatedAt: DateTime(2026, 12, 23),
            ),
        },
      );
}

/// The icon the removed AI assistant button drew (`Icons.auto_awesome`).
const _aiAssistantIcon = Icons.auto_awesome;

class _Calls {
  int print = 0;
  int themeStudio = 0;
}

Future<(MascotController, _Calls)> _pumpDashboard(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  const locale = Locale('en');
  final l10n = lookupAppLocalizations(locale);
  final controller = MascotController();
  addTearDown(controller.dispose);
  final calls = _Calls();
  late HealthDialogProvider dialogs;

  await tester.pumpWidget(ProviderScope(
    overrides: [
      healthEvaluationContextProvider.overrideWithValue(
        SystemHealthTestData.createContext(
          wan: SystemHealthTestData.createWanData(),
          firewall: FirewallTestData.createFirewallData(),
        ),
      ),
      systemHealthProvider.overrideWith(_FixedHealth.new),
    ],
    child: MaterialApp(
      theme: AppTheme.create(
        brightness: Brightness.light,
        seedColor: Colors.blue,
        designThemeBuilder: (c) =>
            CustomDesignTheme.fromJson({'style': 'flat'}),
      ),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Consumer(builder: (context, ref, _) {
          dialogs = HealthDialogProvider(
            ref: ref,
            controller: controller,
            onPrintReport: () async => calls.print++,
            onOpenThemeStudio: () => calls.themeStudio++,
            onNavigate: (_) {},
            getLocale: () => locale,
            getFaqCategoryTitle: (category) => category.displayString(context),
            getFaqItemTitle: (item) => item.displayString(context),
            // On, so all three remaining buttons are on screen at once.
            isThemeStudioEnabled: true,
            getRouterTime: () => DateTime(2026, 12, 23, 9),
            l10n: l10n,
          );
          return Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) =>
                    controller.currentDialog?.contentBuilder
                        ?.call(context, Colors.black) ??
                    const SizedBox.shrink(),
              ),
            ),
          );
        }),
      ),
    ),
  ));

  controller.showDialog(await dialogs.getInitialDialog());
  await tester.pump();
  await tester.pump();
  return (controller, calls);
}

void main() {
  test('MascotToolbarAction has no AI assistant action left', () {
    expect(
      MascotToolbarAction.values,
      [
        MascotToolbarAction.print,
        MascotToolbarAction.themeStudio,
        MascotToolbarAction.faq,
      ],
      reason: '#2161 removed the AI assistant; an action value with no button '
          'and no handler is the button hidden rather than removed',
    );
  });

  group('the mascot toolbar in the health dashboard (#2161)', () {
    testWidgets('offers Print, Theme Studio and FAQ, and no AI assistant',
        (tester) async {
      await _pumpDashboard(tester);
      final toolbar = find.byType(MascotToolbar);
      expect(toolbar, findsOneWidget,
          reason: 'the premise: the opening dialog mounts the toolbar');

      Finder inToolbar(IconData icon) =>
          find.descendant(of: toolbar, matching: find.byIcon(icon));

      expect(inToolbar(Icons.print), findsOneWidget);
      expect(inToolbar(Icons.palette), findsOneWidget);
      expect(inToolbar(Icons.help_outline), findsOneWidget);
      expect(inToolbar(_aiAssistantIcon), findsNothing,
          reason: 'the AI assistant button is still on the mascot toolbar');
      expect(
        find.descendant(of: toolbar, matching: find.byType(InkWell)),
        findsNWidgets(3),
        reason: 'the toolbar has a button other than Print, Theme Studio and '
            'FAQ',
      );
    });

    testWidgets('Print still reaches onPrintReport', (tester) async {
      final (_, calls) = await _pumpDashboard(tester);
      await tester.tap(find.byIcon(Icons.print));
      await tester.pump();
      await tester.pump();
      expect(calls.print, 1);
      expect(calls.themeStudio, 0);
    });

    testWidgets('Theme Studio still reaches onOpenThemeStudio', (tester) async {
      final (_, calls) = await _pumpDashboard(tester);
      await tester.tap(find.byIcon(Icons.palette));
      await tester.pump();
      expect(calls.themeStudio, 1);
      expect(calls.print, 0);
    });

    testWidgets('FAQ still opens the FAQ categories dialog', (tester) async {
      final (controller, calls) = await _pumpDashboard(tester);
      expect(controller.currentDialog?.id, 'health_dashboard');
      await tester.tap(find.byIcon(Icons.help_outline));
      await tester.pump();
      expect(controller.currentDialog?.id, 'faq_categories');
      expect(calls.print + calls.themeStudio, 0);
    });
  });
}
