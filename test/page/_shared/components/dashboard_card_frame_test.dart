import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/components/card_density_scope.dart';
import 'package:privacy_gui/page/_shared/components/card_skeleton.dart';
import 'package:privacy_gui/page/_shared/components/dashboard_card_template.dart';
import 'package:privacy_gui/page/_shared/models/card_density.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../util/dashboard_page_harness.dart';

/// What a frame other than the grid's is given (#2145): the card, whose parts
/// it draws, and its body with the tabs it chooses.
class _RecordingFrame implements DashboardCardFrame {
  DashboardCardTemplate? card;

  /// What to draw of the card; its body alone when null.
  Widget Function(BuildContext context, DashboardCardTemplate card)? draw;

  @override
  Widget build(BuildContext context, DashboardCardTemplate card) {
    this.card = card;
    return draw?.call(context, card) ?? card.frameBody(context);
  }

  @override
  Widget buildLoading(BuildContext context) => const Text('framed loading');
}

void main() {
  Future<void> pump(WidgetTester tester, Widget child) =>
      tester.pumpWidget(MaterialApp(
        theme: dashboardTestTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SizedBox(width: 400, height: 600, child: child)),
      ));

  DashboardCardTemplate tabbed({
    int selected = 0,
    ValueChanged<int>? onTabChanged,
  }) =>
      DashboardCardTemplate.tabbed(
        title: 'Analytics',
        popupValue: '4/6',
        tabs: [
          for (final name in const ['One', 'Two', 'Three', 'Four'])
            CardTab(label: name, content: Text('body of $name')),
        ],
        selectedTabIndex: selected,
        onTabChanged: onTabChanged ?? (_) {},
      );

  testWidgets('without a frame the card draws the grid\'s, as it always has',
      (tester) async {
    await pump(tester, tabbed());

    expect(find.byType(AppCard), findsOneWidget);
    expect(find.text('Analytics'), findsOneWidget);
    expect(find.text('body of One'), findsOneWidget);
  });

  testWidgets('below a frame the frame draws it, handed the card',
      (tester) async {
    final frame = _RecordingFrame()
      ..draw = (context, card) => Text('${card.title}: ${card.popupValue}');
    await pump(tester, DashboardCardFrameScope(frame: frame, child: tabbed()));

    expect(find.text('Analytics: 4/6'), findsOneWidget);
    expect(find.byType(AppCard), findsNothing,
        reason: 'the grid frame is not drawn under it');
  });

  testWidgets(
      'a body with some of the tabs shows the first of them when the '
      'selected one is not among them', (tester) async {
    final frame = _RecordingFrame()
      ..draw = (context, card) => card.frameBody(context, tabs: const [2, 3]);
    await pump(tester, DashboardCardFrameScope(frame: frame, child: tabbed()));

    expect(find.text('body of Three'), findsOneWidget);
    expect(find.text('One'), findsNothing);
    expect(find.text('Two'), findsNothing);
    expect(find.text('Three'), findsOneWidget);
    expect(find.text('Four'), findsOneWidget);
  });

  testWidgets('a tab chosen in such a body is the card\'s own tab',
      (tester) async {
    int? chosen;
    final frame = _RecordingFrame()
      ..draw = (context, card) => card.frameBody(context, tabs: const [2, 3]);
    await pump(
      tester,
      DashboardCardFrameScope(
        frame: frame,
        child: tabbed(selected: 2, onTabChanged: (i) => chosen = i),
      ),
    );

    await tester.tap(find.text('Four'));
    await tester.pumpAndSettle();
    expect(chosen, 3,
        reason: 'the index of the card\'s tab, not the shown one');
  });

  testWidgets('the way to the page is there only for a card with one',
      (tester) async {
    Widget? without;
    Widget? withPage;
    final frame = _RecordingFrame()
      ..draw = (context, card) {
        if (card.detailRoute == null) {
          without = card.frameDetailAction(context);
        } else {
          withPage = card.frameDetailAction(context, identifier: 'x');
        }
        return const SizedBox();
      };
    await pump(
      tester,
      DashboardCardFrameScope(
        frame: frame,
        child: const Column(children: [
          DashboardCardTemplate(title: 'No page', content: SizedBox()),
          DashboardCardTemplate(
              title: 'A page', content: SizedBox(), detailRoute: 'somewhere'),
        ]),
      ),
    );

    expect(without, isNull);
    expect(withPage, isNotNull);
  });

  group('a card still loading', () {
    const skeletons = <String, Widget>{
      'info': CardSkeleton.info(rows: 4),
      'list': CardSkeleton.list(rows: 3),
      'chart': CardSkeleton.chart(),
      'topology': CardSkeleton.topology(),
      'status': CardSkeleton.status(),
    };

    for (final MapEntry(key: name, value: skeleton) in skeletons.entries) {
      testWidgets('($name) is drawn by the frame below one', (tester) async {
        await pump(tester,
            DashboardCardFrameScope(frame: _RecordingFrame(), child: skeleton));

        expect(find.text('framed loading'), findsOneWidget);
        expect(find.byType(AppCard), findsNothing,
            reason: 'the grid\'s placeholder box is not drawn under it');
      });
    }

    testWidgets('draws the grid\'s placeholder without a frame',
        (tester) async {
      await pump(tester, const CardSkeleton.info(rows: 4));

      expect(find.text('framed loading'), findsNothing);
      expect(find.byType(AppCard), findsOneWidget);
    });

    testWidgets('is the frame\'s to draw at the popup density too',
        (tester) async {
      await pump(
        tester,
        DashboardCardFrameScope(
          frame: _RecordingFrame(),
          child: const CardDensityScope(
            density: CardDensity.popup,
            child: CardSkeleton.list(rows: 3),
          ),
        ),
      );

      expect(find.text('framed loading'), findsOneWidget);
    });
  });
}
