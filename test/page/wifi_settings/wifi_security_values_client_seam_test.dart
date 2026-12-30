import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/generated/wi_fi_access_points.g.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/wifi_settings/models/mlo_status.dart';
import 'package:privacy_gui/page/wifi_settings/providers/mlo_status_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_settings_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_write_confirm_provider.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_settings_service.dart';
import 'package:privacy_gui/page/wifi_settings/views/components/wifi_quick_setup_card.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/test_data/wifi_settings_test_data.dart';
import '../../util/diagnostics_seam.dart' show screenOf;

class _MockUspClient extends Mock implements UspClient {}

class _MockUspAuthCoordinator extends Mock implements UspAuthCoordinator {}

final _theme = AppTheme.create(
  brightness: Brightness.light,
  seedColor: Colors.blue,
  designThemeBuilder: (c) => CustomDesignTheme.fromJson({'style': 'flat'}),
);

/// One main network's security as the router reports it: the mode it is on and
/// the modes its AccessPoint lists.
typedef _Ap = ({String mode, String supported});

/// The tri-band fixture with the main networks' AccessPoints (2.4, 5, 6 GHz)
/// on [main]. The guest ones stay as the fixture has them.
WifiData _wifi(List<_Ap> main) {
  final base = WifiSettingsTestData.createTriBandAccessPoints().items;
  final aps = [
    for (final (i, ap) in base.indexed)
      i < 3
          ? WifiSettingsTestData.createAccessPoint(
              instancePath: ap.instancePath,
              ssidReference: ap.ssidReference,
              securityModeEnabled: main[i].mode,
              modesSupported: main[i].supported,
            )
          : ap,
  ];
  return WifiData(
    codegenContext: WifiCodegenContext(
      WifiSettingsTestData.createTriBandRadios(),
      WifiSettingsTestData.createTriBandSsids(),
      WiFiAccessPoints(items: aps),
    ),
  );
}

/// Each main network's mode and supported list, 2.4 / 5 / 6 GHz.
final _cases = <String, List<_Ap>>{
  'WPA2 / WPA3 / WPA3': [
    (mode: 'WPA2-Personal', supported: 'None,WPA2-Personal,WPA3-Personal'),
    (mode: 'WPA3-Personal', supported: 'WPA2-Personal,WPA3-Personal'),
    (mode: 'WPA3-Personal', supported: 'WPA3-Personal'),
  ],
  'open / open / Enhanced Open': [
    (mode: 'None', supported: 'None,OWE,WPA2-Personal,WPA3-Personal'),
    (mode: 'None', supported: 'None,OWE,WPA2-Personal,WPA3-Personal'),
    (mode: 'OWE', supported: 'OWE,WPA3-Personal'),
  ],
  'Enhanced Open everywhere': [
    (mode: 'OWE', supported: 'None,OWE,WPA2-Personal,WPA3-Personal'),
    (mode: 'OWE', supported: 'None,OWE,WPA2-Personal,WPA3-Personal'),
    (mode: 'OWE', supported: 'OWE,WPA3-Personal'),
  ],
  'open 2.4 only': [
    (mode: 'None', supported: 'None,WPA2-Personal,WPA3-Personal'),
    (mode: 'WPA2-Personal', supported: 'None,WPA2-Personal,WPA3-Personal'),
    (mode: 'WPA3-Personal', supported: 'OWE,WPA3-Personal'),
  ],
  'no mode on 2.4 and 5, Enhanced Open on 6': [
    (mode: '', supported: 'None,OWE,WPA2-Personal,WPA3-Personal'),
    (mode: '', supported: 'None,OWE,WPA2-Personal,WPA3-Personal'),
    (mode: 'OWE', supported: 'OWE,WPA3-Personal'),
  ],
  'none in lower case': [
    (mode: 'none', supported: 'none,WPA2-Personal,WPA3-Personal'),
    (mode: 'WPA2-Personal', supported: 'none,WPA2-Personal,WPA3-Personal'),
    (mode: 'WPA3-Personal', supported: 'OWE,WPA3-Personal'),
  ],
};

/// The main Quick Setup group's security as the router reports it, and what
/// the page offers, requires and writes for each mode the user can pick: the
/// real Wi-Fi services and notifier over a mocked [UspClient], the real Quick
/// Setup card (#2189). Pinned on `e95d8873b` before "which modes are open" and
/// "what 6 GHz takes instead" move out of the page models and the card.
void main() {
  late _MockUspClient usp;
  late List<Map<String, dynamic>> sets;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() {
    usp = _MockUspClient();
    sets = [];
    when(() => usp.isAuthenticated).thenReturn(true);
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer((inv) async {
      sets.add(Map<String, dynamic>.from(inv.positionalArguments.first as Map));
      return {
        'success': true,
        'result': {'data': <String, dynamic>{}},
      };
    });
  });

  ProviderContainer containerFor(WifiData data) {
    final container = ProviderContainer(overrides: [
      uspWifiSettingsServiceProvider
          .overrideWithValue(UspWifiSettingsService(usp)),
      mutationGateProvider.overrideWithValue(MutationGate()),
      uspClientProvider.overrideWithValue(usp),
      uspAuthCoordinatorProvider.overrideWithValue(_MockUspAuthCoordinator()),
      wifiDataProvider.overrideWith(() => _FixedWifiData(data)),
      wifiAnswerWindowProvider
          .overrideWithValue(const Duration(milliseconds: 50)),
      wifiReadBackIntervalProvider
          .overrideWithValue(const Duration(milliseconds: 10)),
      wifiSaveDeadlineProvider
          .overrideWithValue(const Duration(milliseconds: 200)),
      mloStatusProvider.overrideWith((ref) async => MloStatus.inactive),
    ]);
    addTearDown(container.dispose);
    container.listen(uspWifiSettingsProvider, (_, __) {});
    container.listen(mloStatusProvider, (_, __) {});
    return container;
  }

  for (final MapEntry(key: name, value: main) in _cases.entries) {
    testWidgets('$name: what the main Quick Setup group offers and requires',
        (tester) async {
      final c = containerFor(_wifi(main));
      await tester.runAsync(() => c.read(wifiDataProvider.future));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      }
      final notifier = c.read(uspWifiSettingsProvider.notifier);
      notifier.setQuickSetupEnabled(true);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: _theme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: SingleChildScrollView(
                child: WifiQuickSetupCard(isGuest: false)),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      final read =
          c.read(uspWifiSettingsProvider).settings.current.quickSetupMain!;
      final original =
          c.read(uspWifiSettingsProvider).settings.original.quickSetupMain;
      final lines = <String>[
        'read mode "${read.securityMode}" offers ${read.supportedSecurityModes} '
            'open ${read.hasOpenNetwork}',
        'as read: password ${read.isPasswordRequired(original)} '
            'mode ${read.isSecurityModeRequired(original)} '
            'valid ${read.isValid(original)}',
      ];
      for (final mode in read.supportedSecurityModes) {
        notifier.updateQuickSetupField(
            isGuest: false, securityMode: mode, password: '');
        await tester.pumpAndSettle();
        final picked =
            c.read(uspWifiSettingsProvider).settings.current.quickSetupMain!;
        lines.add(
            'pick "$mode": password ${picked.isPasswordRequired(original)} '
            'mode ${picked.isSecurityModeRequired(original)} '
            'valid ${picked.isValid(original)} '
            'card ${screenOf(tester, find.byType(WifiQuickSetupCard))}');
        notifier.updateQuickSetupField(
            isGuest: false, securityMode: mode, password: 'NewPass-123');
        await tester.pumpAndSettle();
        final keyed =
            c.read(uspWifiSettingsProvider).settings.current.quickSetupMain!;
        lines.add('pick "$mode" with a password: '
            'password ${keyed.isPasswordRequired(original)} '
            'mode ${keyed.isSecurityModeRequired(original)} '
            'valid ${keyed.isValid(original)}');
      }
      notifier.updateQuickSetupField(
          isGuest: false,
          securityMode: read.securityMode,
          password: 'NewPass-123');
      await tester.pumpAndSettle();
      final typed =
          c.read(uspWifiSettingsProvider).settings.current.quickSetupMain!;
      lines.add(
          'typed a password: password ${typed.isPasswordRequired(original)} '
          'mode ${typed.isSecurityModeRequired(original)} '
          'valid ${typed.isValid(original)}');

      expect(lines, _offers[name]);
    });

    testWidgets('$name: what a Quick Setup save writes for each mode',
        (tester) async {
      final lines = <String>[];
      final supported = {
        for (final ap in main) ...ap.supported.split(','),
      }.toList();
      // The modes the group offers, and the mode as read ("" when the bands
      // differ, which keeps each band's own).
      for (final mode in [...supported, null]) {
        sets.clear();
        final c = containerFor(_wifi(main));
        await tester.runAsync(() => c.read(wifiDataProvider.future));
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        }
        final notifier = c.read(uspWifiSettingsProvider.notifier);
        notifier.setQuickSetupEnabled(true);
        notifier.updateQuickSetupField(
            isGuest: false,
            securityMode: mode ??
                c
                    .read(uspWifiSettingsProvider)
                    .settings
                    .current
                    .quickSetupMain!
                    .securityMode,
            password: 'NewPass-123');
        Object? error;
        await tester.runAsync(() async {
          try {
            await notifier.save();
          } catch (e) {
            error = e;
          }
        });
        lines.add('save ${mode == null ? 'as read' : '"$mode"'}: '
            '${error == null ? '' : 'threw ${error.runtimeType} '}'
            '${[
          for (final s in sets)
            for (final e in s.entries)
              if (e.key.endsWith('Security.ModeEnabled')) '${e.key}=${e.value}',
        ]}');
      }

      expect(lines, _writes[name]);
    });
  }
}

// Read from a run on the base (e95d8873b). A case missing here fails.
const _offers = <String, List<String>>{
  'WPA2 / WPA3 / WPA3': [
    'read mode "" offers [WPA2-Personal, WPA3-Personal] open false',
    'as read: password false mode false valid true',
    'pick "WPA2-Personal": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, WPA2-Personal, 6 GHz: WPA3-Personal, icon:e048]',
    'pick "WPA2-Personal" with a password: password true mode false valid true',
    'pick "WPA3-Personal": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, WPA3-Personal, icon:e048]',
    'pick "WPA3-Personal" with a password: password true mode false valid true',
    'typed a password: password true mode false valid true',
  ],
  'open / open / Enhanced Open': [
    'read mode "None" offers [None, OWE, WPA2-Personal, WPA3-Personal] open true',
    'as read: password false mode false valid true',
    'pick "None": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, None, 6 GHz: OWE, icon:e048]',
    'pick "None" with a password: password false mode false valid true',
    'pick "OWE": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, OWE, icon:e048]',
    'pick "OWE" with a password: password false mode false valid true',
    'pick "WPA2-Personal": password true mode false valid false card [Main, Name, Home, icon:e048, Password, (Required), icon:e048, Security mode, WPA2-Personal, 6 GHz: WPA3-Personal, icon:e048]',
    'pick "WPA2-Personal" with a password: password true mode false valid true',
    'pick "WPA3-Personal": password true mode false valid false card [Main, Name, Home, icon:e048, Password, (Required), icon:e048, Security mode, WPA3-Personal, icon:e048]',
    'pick "WPA3-Personal" with a password: password true mode false valid true',
    'typed a password: password false mode false valid true',
  ],
  'Enhanced Open everywhere': [
    'read mode "OWE" offers [None, OWE, WPA2-Personal, WPA3-Personal] open true',
    'as read: password false mode false valid true',
    'pick "None": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, None, 6 GHz: OWE, icon:e048]',
    'pick "None" with a password: password false mode false valid true',
    'pick "OWE": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, OWE, icon:e048]',
    'pick "OWE" with a password: password false mode false valid true',
    'pick "WPA2-Personal": password true mode false valid false card [Main, Name, Home, icon:e048, Password, (Required), icon:e048, Security mode, WPA2-Personal, 6 GHz: WPA3-Personal, icon:e048]',
    'pick "WPA2-Personal" with a password: password true mode false valid true',
    'pick "WPA3-Personal": password true mode false valid false card [Main, Name, Home, icon:e048, Password, (Required), icon:e048, Security mode, WPA3-Personal, icon:e048]',
    'pick "WPA3-Personal" with a password: password true mode false valid true',
    'typed a password: password false mode false valid true',
  ],
  'open 2.4 only': [
    'read mode "" offers [None, WPA2-Personal, WPA3-Personal] open true',
    'as read: password false mode false valid true',
    'pick "None": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, None, 6 GHz: OWE, icon:e048]',
    'pick "None" with a password: password false mode false valid true',
    'pick "WPA2-Personal": password true mode false valid false card [Main, Name, Home, icon:e048, Password, (Required), icon:e048, Security mode, WPA2-Personal, 6 GHz: WPA3-Personal, icon:e048]',
    'pick "WPA2-Personal" with a password: password true mode false valid true',
    'pick "WPA3-Personal": password true mode false valid false card [Main, Name, Home, icon:e048, Password, (Required), icon:e048, Security mode, WPA3-Personal, icon:e048]',
    'pick "WPA3-Personal" with a password: password true mode false valid true',
    'typed a password: password true mode true valid false',
  ],
  'no mode on 2.4 and 5, Enhanced Open on 6': [
    'read mode "" offers [None, OWE, WPA2-Personal, WPA3-Personal] open true',
    'as read: password false mode false valid true',
    'pick "None": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, None, 6 GHz: OWE, icon:e048]',
    'pick "None" with a password: password false mode false valid true',
    'pick "OWE": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, OWE, icon:e048]',
    'pick "OWE" with a password: password false mode false valid true',
    'pick "WPA2-Personal": password true mode false valid false card [Main, Name, Home, icon:e048, Password, (Required), icon:e048, Security mode, WPA2-Personal, 6 GHz: WPA3-Personal, icon:e048]',
    'pick "WPA2-Personal" with a password: password true mode false valid true',
    'pick "WPA3-Personal": password true mode false valid false card [Main, Name, Home, icon:e048, Password, (Required), icon:e048, Security mode, WPA3-Personal, icon:e048]',
    'pick "WPA3-Personal" with a password: password true mode false valid true',
    'typed a password: password true mode true valid false',
  ],
  'none in lower case': [
    'read mode "" offers [none, WPA2-Personal, WPA3-Personal] open false',
    'as read: password false mode false valid true',
    'pick "none": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, none, 6 GHz: WPA3-Personal, icon:e048]',
    'pick "none" with a password: password true mode false valid true',
    'pick "WPA2-Personal": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, WPA2-Personal, 6 GHz: WPA3-Personal, icon:e048]',
    'pick "WPA2-Personal" with a password: password true mode false valid true',
    'pick "WPA3-Personal": password false mode false valid true card [Main, Name, Home, icon:e048, Password, (Unchanged), icon:e048, Security mode, WPA3-Personal, icon:e048]',
    'pick "WPA3-Personal" with a password: password true mode false valid true',
    'typed a password: password true mode false valid true',
  ],
};
const _writes = <String, List<String>>{
  'WPA2 / WPA3 / WPA3': [
    'save "None": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=None, Device.WiFi.AccessPoint.2.Security.ModeEnabled=None, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
    'save "WPA2-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save "WPA3-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save as read: [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
  ],
  'open / open / Enhanced Open': [
    'save "None": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=None, Device.WiFi.AccessPoint.2.Security.ModeEnabled=None, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
    'save "OWE": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.2.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
    'save "WPA2-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save "WPA3-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save as read: [Device.WiFi.AccessPoint.1.Security.ModeEnabled=None, Device.WiFi.AccessPoint.2.Security.ModeEnabled=None, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
  ],
  'Enhanced Open everywhere': [
    'save "None": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=None, Device.WiFi.AccessPoint.2.Security.ModeEnabled=None, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
    'save "OWE": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.2.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
    'save "WPA2-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save "WPA3-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save as read: [Device.WiFi.AccessPoint.1.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.2.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
  ],
  'open 2.4 only': [
    'save "None": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=None, Device.WiFi.AccessPoint.2.Security.ModeEnabled=None, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
    'save "WPA2-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save "WPA3-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save "OWE": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.2.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
    'save as read: [Device.WiFi.AccessPoint.1.Security.ModeEnabled=None, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
  ],
  'no mode on 2.4 and 5, Enhanced Open on 6': [
    'save "None": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=None, Device.WiFi.AccessPoint.2.Security.ModeEnabled=None, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
    'save "OWE": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.2.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
    'save "WPA2-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save "WPA3-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save as read: [Device.WiFi.AccessPoint.1.Security.ModeEnabled=, Device.WiFi.AccessPoint.2.Security.ModeEnabled=, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
  ],
  'none in lower case': [
    'save "none": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=none, Device.WiFi.AccessPoint.2.Security.ModeEnabled=none, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save "WPA2-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save "WPA3-Personal": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA3-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
    'save "OWE": [Device.WiFi.AccessPoint.1.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.2.Security.ModeEnabled=OWE, Device.WiFi.AccessPoint.3.Security.ModeEnabled=OWE]',
    'save as read: [Device.WiFi.AccessPoint.1.Security.ModeEnabled=none, Device.WiFi.AccessPoint.2.Security.ModeEnabled=WPA2-Personal, Device.WiFi.AccessPoint.3.Security.ModeEnabled=WPA3-Personal]',
  ],
};

class _FixedWifiData extends AsyncNotifier<WifiData>
    implements WifiDataNotifier {
  _FixedWifiData(this._data);

  final WifiData _data;

  @override
  Future<WifiData> build() async => _data;

  @override
  Future<void> refreshUtilization() async {}

  @override
  Future<void> refreshUtilizationOrThrow() async {}
}
