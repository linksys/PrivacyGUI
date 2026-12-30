import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/time_settings_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/timezone_definitions.dart';
import 'package:privacy_gui/page/admin/cards/usp_time_settings_card.dart';
import 'package:privacy_gui/page/admin/providers/time_data_provider.dart';
import 'package:privacy_gui/page/admin/services/usp_time_data_service.dart';
import 'package:privacy_gui/page/admin/views/components/usp_timezone_card.dart';
import 'package:ui_kit_library/ui_kit.dart';

class _MockUspClient extends Mock implements UspClient {}

final _theme = AppTheme.create(
  brightness: Brightness.light,
  seedColor: Colors.blue,
  designThemeBuilder: (c) => CustomDesignTheme.fromJson({'style': 'flat'}),
);

/// `Device.Time.` as the router reports it, with [status].
Map<String, dynamic> _time(String status) => {
      'Device.Time.Enable': true,
      'Device.Time.Status': status,
      'Device.Time.NTPServer1': 'time.google.com',
      'Device.Time.NTPServer2': 'pool.ntp.org',
      'Device.Time.LocalTimeZone': 'CST-8',
      'Device.Time.CurrentLocalTime': '2026-12-30T10:00:00+08:00',
      'Device.Time.X_LINKSYS_TimeZoneID': '',
      'Device.Time.X_LINKSYS_AutoAdjustForDST': false,
      'Device.Time.X_LINKSYS_LocalTimeZoneName': '',
    };

class _FixedTimeData extends TimeDataNotifier {
  _FixedTimeData(this._model);
  final TimeSettingsUIModel _model;

  @override
  Future<TimeData> build() async => TimeData(model: _model);
}

/// The time sync badge on both time cards, from each `Device.Time.Status` the
/// router sends, read through the real service over a mocked [UspClient]
/// (#2189). Pinned on `1f8098526` before "is it synchronized" moved from the
/// page model into the service.
void main() {
  late _MockUspClient usp;
  late Map<String, dynamic> router;

  setUpAll(() => registerFallbackValue(<String>[]));

  setUp(() {
    usp = _MockUspClient();
    router = {};
    Future<Map<String, dynamic>> answer(Invocation _) async => router;
    when(() => usp.get(any())).thenAnswer(answer);
    when(() => usp.get(any(), priority: any(named: 'priority')))
        .thenAnswer(answer);
  });

  /// The badge's text and whether it is drawn in the success colour.
  String badgeOf(WidgetTester tester) {
    final badge = tester.widget<AppBadge>(find.byType(AppBadge).first);
    final colors = _theme.extension<AppColorScheme>();
    final tone = badge.color == colors?.semanticSuccess
        ? 'success'
        : badge.color == colors?.semanticWarning
            ? 'warning'
            : 'other';
    return '${badge.label} ($tone)';
  }

  Widget host(Widget child, Locale locale) => MaterialApp(
        theme: _theme,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SizedBox(width: 800, child: child)),
      );

  for (final status in _statuses) {
    for (final locale in const [Locale('en'), Locale('de')]) {
      group('Device.Time.Status "$status", $locale', () {
        testWidgets('the time settings card', (tester) async {
          router = _time(status);
          final model = await UspTimeDataService(usp).fetch();
          await tester.pumpWidget(ProviderScope(
            overrides: [
              timeDataProvider.overrideWith(() => _FixedTimeData(model)),
            ],
            child: host(UspTimeSettingsCard(), locale),
          ));
          await tester.pumpAndSettle();

          expect(badgeOf(tester), _settingsCard['$status $locale']);
        });

        testWidgets('the time zone card', (tester) async {
          router = _time(status);
          final model = await UspTimeDataService(usp).fetch();
          await tester.pumpWidget(host(
              UspTimezoneCard(
                timeSettings: model,
                zones: kTimeZoneDefinitions,
                onEdit: () {},
              ),
              locale));
          await tester.pumpAndSettle();

          expect(badgeOf(tester), _zoneCard['$status $locale']);
        });
      });
    }
  }
}

/// TR-181's `Device.Time.Status` values, an empty one, and one in the wrong
/// case.
const _statuses = [
  'Disabled',
  'Unsynchronized',
  'Synchronized',
  'Error_FailedToSynchronize',
  'Error',
  '',
  'synchronized',
];

// Read from a run on the base (1f8098526). A status missing here fails.
const _settingsCard = <String, String>{
  "Disabled en": "Disabled (warning)",
  "Disabled de": "Disabled (warning)",
  "Unsynchronized en": "Unsynchronized (warning)",
  "Unsynchronized de": "Unsynchronized (warning)",
  "Synchronized en": "Synchronized (success)",
  "Synchronized de": "Synchronisiert (success)",
  "Error_FailedToSynchronize en": "Error_FailedToSynchronize (warning)",
  "Error_FailedToSynchronize de": "Error_FailedToSynchronize (warning)",
  "Error en": "Error (warning)",
  "Error de": "Error (warning)",
  " en": " (warning)",
  " de": " (warning)",
  "synchronized en": "synchronized (warning)",
  "synchronized de": "synchronized (warning)",
};
const _zoneCard = <String, String>{
  "Disabled en": "Disabled (warning)",
  "Disabled de": "Disabled (warning)",
  "Unsynchronized en": "Unsynchronized (warning)",
  "Unsynchronized de": "Unsynchronized (warning)",
  "Synchronized en": "Synchronized (success)",
  "Synchronized de": "Synchronized (success)",
  "Error_FailedToSynchronize en": "Error_FailedToSynchronize (warning)",
  "Error_FailedToSynchronize de": "Error_FailedToSynchronize (warning)",
  "Error en": "Error (warning)",
  "Error de": "Error (warning)",
  " en": " (warning)",
  " de": " (warning)",
  "synchronized en": "synchronized (warning)",
  "synchronized de": "synchronized (warning)",
};
