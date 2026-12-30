import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/wifi_band.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/channel_finder/models/auto_channel_status.dart';
import 'package:privacy_gui/page/channel_finder/views/components/channel_finder_auto_channel.dart';
import 'package:ui_kit_library/ui_kit.dart';

final _now = DateTime.utc(2026, 12, 12, 9);

/// [statuses] in English, with the clock at [_now] for the build and the
/// checks the test runs in [body].
Future<void> _pump(
  WidgetTester tester,
  List<AutoChannelStatus> statuses, {
  Locale locale = const Locale('en'),
  required void Function() body,
}) =>
    withClock(Clock.fixed(_now), () async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.create(
          brightness: Brightness.light,
          seedColor: Colors.blue,
          designThemeBuilder: (c) =>
              CustomDesignTheme.fromJson({'style': 'flat'}),
        ),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: ChannelFinderAutoChannel(statuses: statuses)),
      ));
      body();
    });

AutoChannelStatus _checked(AutoChannelStatusKind kind, Duration ago,
        {int? channel = 36}) =>
    AutoChannelStatus(
      band: '5GHz',
      wifiBand: WifiBand.ghz5,
      kind: kind,
      checkedAt: _now.subtract(ago),
      channel: channel,
    );

void main() {
  group('ChannelFinderAutoChannel (#2010)', () {
    testWidgets('a heading, then one line per band', (tester) async {
      await _pump(tester, const [
        AutoChannelStatus(
            band: '2.4GHz',
            wifiBand: WifiBand.ghz2_4,
            kind: AutoChannelStatusKind.off),
        AutoChannelStatus(
            band: '6GHz',
            wifiBand: WifiBand.ghz6,
            kind: AutoChannelStatusKind.notChecked),
      ], body: () {
        expect(find.text('Auto Channel'), findsOneWidget);
        expect(find.text('2.4GHz · Off'), findsOneWidget);
        expect(find.text('6GHz · Not checked yet'), findsOneWidget);
      });
    });

    testWidgets('each kind of line', (tester) async {
      await _pump(tester, [
        _checked(AutoChannelStatusKind.kept, const Duration(hours: 5)),
        _checked(AutoChannelStatusKind.changed, const Duration(hours: 5),
            channel: 149),
        _checked(AutoChannelStatusKind.failed, const Duration(hours: 5)),
        const AutoChannelStatus(
            band: '5GHz',
            wifiBand: WifiBand.ghz5,
            kind: AutoChannelStatusKind.movedByRadar,
            channel: 100),
      ], body: () {
        expect(find.text('5GHz · Checked 5 hours ago, channel kept'),
            findsOneWidget);
        expect(find.text('5GHz · Checked 5 hours ago, moved to channel 149'),
            findsOneWidget);
        expect(find.text('5GHz · Last check 5 hours ago did not finish'),
            findsOneWidget);
        expect(find.text('5GHz · Moved to channel 100 after radar detection'),
            findsOneWidget);
      });
    });

    // The check runs at 02:00 router time, which a remote session may see in
    // another time zone, so the age never names a time of day.
    testWidgets('the age: just now under an hour, then hours, then days',
        (tester) async {
      await _pump(tester, [
        _checked(AutoChannelStatusKind.kept, const Duration(minutes: 59)),
        _checked(AutoChannelStatusKind.failed, const Duration(hours: 1)),
        _checked(AutoChannelStatusKind.failed,
            const Duration(hours: 23, minutes: 59)),
        _checked(AutoChannelStatusKind.changed, const Duration(hours: 24)),
        _checked(AutoChannelStatusKind.changed, const Duration(days: 12),
            channel: 40),
      ], body: () {
        expect(
            find.text('5GHz · Checked just now, channel kept'), findsOneWidget);
        expect(find.text('5GHz · Last check 1 hour ago did not finish'),
            findsOneWidget);
        expect(find.text('5GHz · Last check 23 hours ago did not finish'),
            findsOneWidget);
        expect(find.text('5GHz · Checked 1 day ago, moved to channel 36'),
            findsOneWidget);
        expect(find.text('5GHz · Checked 12 days ago, moved to channel 40'),
            findsOneWidget);
      });
    });

    testWidgets('a check this device\'s clock puts in the future is just now',
        (tester) async {
      await _pump(tester, [
        _checked(AutoChannelStatusKind.kept, const Duration(minutes: -10)),
      ], body: () {
        expect(
            find.text('5GHz · Checked just now, channel kept'), findsOneWidget);
      });
    });

    // A changed line with no channel: the radio has moved again since the
    // check, or the router does not say where it is (PR #2116 review, W1).
    testWidgets('a move with no channel to name says "another channel"',
        (tester) async {
      await _pump(tester, [
        _checked(AutoChannelStatusKind.changed, const Duration(hours: 2),
            channel: null),
      ], body: () {
        expect(
            find.text('5GHz · Checked 2 hours ago, moved to another channel'),
            findsOneWidget);
      });
    });

    testWidgets('a translated line puts the age where its language does',
        (tester) async {
      await _pump(
          tester,
          [
            _checked(AutoChannelStatusKind.kept, const Duration(days: 3)),
          ],
          locale: const Locale('de'), body: () {
        expect(find.text('5GHz · Geprüft vor 3 Tagen, Kanal beibehalten'),
            findsOneWidget);
      });
    });
  });
}
