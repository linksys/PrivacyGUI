import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/framework/preservable.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/instant_setup/services/pnp_service.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_feature_state.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_settings.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_status.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_internet_settings_form.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_wan_connection_type.dart';
import 'package:privacy_gui/page/internet_settings/providers/auto_ipoe_data_provider.dart';
import 'package:privacy_gui/page/internet_settings/providers/auto_ipoe_page_provider.dart';
import 'package:privacy_gui/page/internet_settings/services/auto_ipoe_service.dart';
import 'package:privacy_gui/page/internet_settings/views/sections/usp_ipv4_section.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../util/diagnostics_seam.dart' show screenOf;

class _MockUspClient extends Mock implements UspClient {}

final _theme = AppTheme.create(
  brightness: Brightness.light,
  seedColor: Colors.blue,
  designThemeBuilder: (c) => CustomDesignTheme.fromJson({'style': 'flat'}),
);

const _baseUrl = 'https://router.test';
const _object = 'Device.X_LINKSYS_AutoIPoE.';
const _storageKey = 'auto-ipoe-submission:$_baseUrl';

/// The request this browser remembers sending.
const _id = '3f2b8c1e-9a4d-4e6f-8b2a-1c5d7e9f0a3b';

/// A request this browser did not send.
const _otherId = '7c1d2e3f-4a5b-4c6d-9e8f-0a1b2c3d4e5f';

// ---------------------------------------------------------------------------
// What the router reports, written out as the firmware sends it. These are
// not built from the app's own models, so a parser and its fixtures cannot
// drift together.
// ---------------------------------------------------------------------------

const _capabilities = <String, dynamic>{
  'isSupported': true,
  'supportedModes': [
    'Auto',
    'V6PlusStaticIP',
    'BIGLOBEStaticIP',
    'StandardIPIP',
    'TransixStaticIP',
  ],
  'blocksManualIPv6Configuration': true,
  'requiresResetOnExit': true,
};

const _settingsAuto = <String, dynamic>{
  'isEnabled': true,
  'selectedMode': 'Auto',
};

const _settingsDisabled = <String, dynamic>{
  'isEnabled': false,
  'selectedMode': 'Disabled',
};

const _log = <String, dynamic>{
  'content': 'Auto-IPoE started\nChecking IPv6\n### End of logging',
  'isComplete': true,
  'rebootRecommended': false,
};

Map<String, dynamic> _terminal(
  String phase,
  int exitCode,
  String reason, {
  String operation = 'auto_ipoe',
  bool verified = false,
}) =>
    {
      'phase': phase,
      'operation': operation,
      'exitCode': exitCode,
      'reason': reason,
      'connectivityVerified': verified,
    };

/// An Apply of [_id] that finished with MAP-E up and the Internet checked.
final _completedMapE = <String, dynamic>{
  'isEnabled': true,
  'isCurrentWANType': true,
  'selectedMode': 'Auto',
  'applyState': 'Active',
  'runtimeType': 'MAPE',
  'currentVNE': 'v6plus',
  'blockIPv6ManualConfiguration': true,
  'isBusy': false,
  'needsResetBeforeLeaving': true,
  'lastResult': 'Completed',
  'progressPhase': 'Completed',
  'connectivityVerified': true,
  'terminalResultSupported': true,
  'terminalResult': _terminal('completed', 0, 'Completed', verified: true),
  'requestId': _id,
  'operationId': _id,
  'exitCode': 0,
  'accepted': true,
};

/// An Apply of [_id] that ended in [reason].
Map<String, dynamic> _failed(String reason,
        {String mode = 'Auto', int exitCode = 1}) =>
    {
      'isEnabled': true,
      'isCurrentWANType': true,
      'selectedMode': mode,
      'applyState': 'Failed',
      'runtimeType': 'None',
      'blockIPv6ManualConfiguration': true,
      'isBusy': false,
      'needsResetBeforeLeaving': true,
      'lastResult': 'Failed',
      'lastError': reason,
      'progressPhase': 'Failed',
      'connectivityVerified': false,
      'terminalResultSupported': true,
      'terminalResult': _terminal('failed', exitCode, reason),
      'requestId': _id,
      'operationId': _id,
      'exitCode': exitCode,
      'accepted': true,
    };

/// An Apply of [requestId] still running, at [phase].
Map<String, dynamic> _running(String phase,
        {String requestId = _id, int? attempt, int? total}) =>
    {
      'isEnabled': true,
      'isCurrentWANType': true,
      'selectedMode': 'Auto',
      'applyState': 'Applying',
      'runtimeType': 'None',
      'blockIPv6ManualConfiguration': true,
      'isBusy': true,
      'needsResetBeforeLeaving': true,
      'progressPhase': phase,
      if (attempt != null) 'progressAttempt': attempt,
      if (total != null) 'progressTotal': total,
      'terminalResultSupported': true,
      'requestId': requestId,
      'operationId': requestId,
      'accepted': true,
    };

/// A Reset of [_id] that ended with [lastResult] and [terminal].
Map<String, dynamic> _reset(
  String lastResult,
  Map<String, dynamic> terminal, {
  int exitCode = 0,
}) =>
    {
      'isEnabled': false,
      'isCurrentWANType': true,
      'selectedMode': 'Disabled',
      'applyState': 'Idle',
      'runtimeType': 'None',
      'blockIPv6ManualConfiguration': false,
      'isBusy': false,
      'needsResetBeforeLeaving': false,
      'lastResult': lastResult,
      'connectivityVerified': false,
      'terminalResultSupported': true,
      'terminalResult': terminal,
      'requestId': _id,
      'operationId': _id,
      'exitCode': exitCode,
      'accepted': true,
    };

/// Nothing set up: Auto-IPoE off, nothing running.
const _idle = <String, dynamic>{
  'isEnabled': false,
  'isCurrentWANType': false,
  'selectedMode': 'Disabled',
  'applyState': 'Idle',
  'runtimeType': 'None',
  'blockIPv6ManualConfiguration': false,
  'isBusy': false,
  'needsResetBeforeLeaving': false,
  'terminalResultSupported': true,
};

/// One status the router reports, and the request this browser remembers.
typedef _Case = ({
  Map<String, dynamic> status,
  Map<String, dynamic> settings,
  bool? reset, // null: no request remembered
});

_Case _apply(Map<String, dynamic> status,
        {Map<String, dynamic> settings = _settingsAuto}) =>
    (status: status, settings: settings, reset: false);

final _cases = <String, _Case>{
  // Apply finished.
  'completed, MAP-E': _apply(_completedMapE),
  'completed, DHCPAuto under Auto':
      _apply({..._completedMapE, 'runtimeType': 'DHCPAuto'}),
  'DHCPAuto under a static mode': _apply({
    ..._completedMapE,
    'runtimeType': 'DHCPAuto',
    'selectedMode': 'V6PlusStaticIP'
  }),
  'completed, Internet not verified at top level':
      _apply({..._completedMapE, 'connectivityVerified': false}),
  'completed, terminal result not verified': _apply({
    ..._completedMapE,
    'terminalResult': _terminal('completed', 0, 'Completed'),
  }),
  'completed, apply state not Active':
      _apply({..._completedMapE, 'applyState': 'Idle'}),
  'busy (75)': _apply({
    ..._failed('Busy', exitCode: 75),
    'applyState': 'Idle',
    'lastResult': 'Busy',
    'lastError': null,
    'progressPhase': null,
    'terminalResult': _terminal('busy', 75, 'Busy'),
  }..removeWhere((_, v) => v == null)),
  'terminal result busy, exit 1 at top level': _apply({
    ..._failed('Busy'),
    'applyState': 'Idle',
    'lastResult': 'Busy',
    'lastError': null,
    'progressPhase': null,
    'terminalResult': _terminal('busy', 75, 'Busy'),
  }..removeWhere((_, v) => v == null)),
  'exit 75 without a terminal result': _apply({
    ..._failed('Busy', exitCode: 75),
    'terminalResult': null,
  }..removeWhere((_, v) => v == null)),
  'retry scheduled': _apply({
    ..._failed('RetryScheduled', exitCode: 0),
    'applyState': 'Applying',
    'progressPhase': 'RetryScheduled',
    'lastError': null,
    'terminalResult': _terminal('retry_scheduled', 0, 'RetryScheduled'),
  }..removeWhere((_, v) => v == null)),
  'failed: ConnectivityFailed': _apply(_failed('ConnectivityFailed')),
  'failed: ProviderUnavailable': _apply(_failed('ProviderUnavailable')),
  'failed: WaitingForIPv6': _apply(_failed('WaitingForIPv6')),
  'failed: DADDuplicate': _apply(_failed('DADDuplicate')),
  'failed: ProcessFailed': _apply(_failed('ProcessFailed')),
  'failed: InvalidBIGLOBEStaticIPSettings': _apply(
      _failed('InvalidBIGLOBEStaticIPSettings', mode: 'BIGLOBEStaticIP'),
      settings: {'isEnabled': true, 'selectedMode': 'BIGLOBEStaticIP'}),
  'failed: MissingV6PlusStaticIPSettings': _apply(
      _failed('MissingV6PlusStaticIPSettings', mode: 'V6PlusStaticIP'),
      settings: {'isEnabled': true, 'selectedMode': 'V6PlusStaticIP'}),
  'failed: MissingTransixStaticIPSettings under Auto':
      _apply(_failed('MissingTransixStaticIPSettings')),
  'failed: a reason the app does not know':
      _apply(_failed('SomethingNewFromFirmware')),
  'failed: exit 1 with a completed terminal result': _apply({
    ..._completedMapE,
    'exitCode': 1,
  }),
  // Older firmware, which reports no terminal result. Since step 2 (#2189)
  // only a terminal result ends an Apply, so neither has finished.
  'legacy firmware: failed': _apply({
    ..._failed('ConnectivityFailed'),
    'terminalResultSupported': false,
    'terminalResult': null,
  }..removeWhere((_, v) => v == null)),
  'legacy firmware: completed': _apply({
    ..._completedMapE,
    'terminalResultSupported': false,
    'terminalResult': null,
  }..removeWhere((_, v) => v == null)),
  // Apply still running.
  'running: Detecting': _apply(_running('Detecting')),
  'running: Provisioning': _apply(_running('Provisioning')),
  'running: ApplyingNetwork': _apply(_running('ApplyingNetwork')),
  'running: ValidatingTunnel': _apply(_running('ValidatingTunnel')),
  'running: CheckingInternet, attempt 2 of 5':
      _apply(_running('CheckingInternet', attempt: 2, total: 5)),
  'running: CheckingInternet, attempt past the total':
      _apply(_running('CheckingInternet', attempt: 6, total: 5)),
  'running: RetryScheduled': _apply(_running('RetryScheduled')),
  'running: Completed but not yet verified': _apply(_running('Completed')),
  'running: legacy phase token applying_network':
      _apply(_running('applying_network')),
  'running: no phase': _apply(_running('')..remove('progressPhase')),
  'another request is running':
      _apply(_running('ApplyingNetwork', requestId: _otherId)),
  'not busy, no exit code yet': _apply({
    ..._completedMapE,
    'exitCode': null,
  }..removeWhere((_, v) => v == null)),
  // Reset.
  'reset completed': (
    status: _reset('ResetCompleted',
        _terminal('completed', 0, 'ResetCompleted', operation: 'reset')),
    settings: _settingsDisabled,
    reset: true,
  ),
  'reset: lastResult is not ResetCompleted': (
    status: _reset('Completed',
        _terminal('completed', 0, 'ResetCompleted', operation: 'reset')),
    settings: _settingsDisabled,
    reset: true,
  ),
  'reset: terminal result names the Apply': (
    status: _reset('ResetCompleted',
        _terminal('completed', 0, 'ResetCompleted', operation: 'auto_ipoe')),
    settings: _settingsDisabled,
    reset: true,
  ),
  'reset failed': (
    status: _reset('ResetFailed',
        _terminal('failed', 1, 'ResetFailed', operation: 'reset'),
        exitCode: 1),
    settings: _settingsDisabled,
    reset: true,
  ),
  // Nothing remembered.
  'no request remembered, IPoE active': (
    status: {..._completedMapE, 'requestId': _otherId, 'operationId': _otherId},
    settings: _settingsAuto,
    reset: null,
  ),
};

/// Errors an Apply receipt can carry when the router refuses it; null: the
/// receipt says only `accepted: false`.
const _rejections = <String?>[
  'ErrorAlreadyRunning',
  null,
  'InvalidMode',
  'MissingBIGLOBEStaticIPSettings',
  'ErrorRequiredParameter',
  'ErrorSomethingNew',
  'ErrorTimeout',
  'ConnectivityFailed',
];

Map<String, dynamic> _leaves(_Case c) => {
      '${_object}APIVersion': '1',
      '${_object}Capabilities': jsonEncode(_capabilities),
      '${_object}Settings': jsonEncode(c.settings),
      '${_object}Status': jsonEncode(c.status),
      '${_object}Log': jsonEncode(_log),
    };

final _ipoeForm = InternetSettingsFeatureState(
  settings: Preservable(
    original: const InternetSettingsSettings(
        form:
            UspInternetSettingsForm(connectionType: UspWanConnectionType.ipoe)),
    current: const InternetSettingsSettings(
        form:
            UspInternetSettingsForm(connectionType: UspWanConnectionType.ipoe)),
  ),
  status: const InternetSettingsStatus(isLoading: false),
);

/// What the router reports about Auto-IPoE, and what the Internet Settings
/// IPv4 section shows for it: the real Auto-IPoE service, data and page
/// notifiers over a mocked [UspClient], the real section (#2189). Also what
/// PnP's Internet check concludes from the same reports.
///
/// Pinned on `e95d8873b` before the firmware's values (exit codes, reasons,
/// phases, the "verified active" rule) move out of the page models, the
/// providers and the views. The test enters only where the page does: a
/// remembered request in browser storage, a Status read, and a Save.
void main() {
  late _MockUspClient usp;
  late Map<String, dynamic> leaves;
  late Map<String, dynamic>? receipt;

  setUp(() {
    usp = _MockUspClient();
    receipt = null;
    when(() => usp.baseUrl).thenReturn(_baseUrl);
    when(() => usp.isAuthenticated).thenReturn(true);
    when(() => usp.connectionGeneration).thenReturn(0);
    when(() => usp.get(any(), fresh: any(named: 'fresh')))
        .thenAnswer((_) async => leaves);
    when(() => usp.operate(
          any(),
          args: any(named: 'args'),
          retryOnAuthFailure: any(named: 'retryOnAuthFailure'),
          redactArguments: any(named: 'redactArguments'),
        )).thenAnswer((inv) async {
      final args = inv.namedArguments[#args] as Map<String, String>;
      return {
        'Result': jsonEncode({
          ...?receipt,
          'requestId': args['RequestId'],
          'operationId': args['RequestId'],
        }),
      };
    });
  });

  ProviderContainer containerFor() {
    final container = ProviderContainer(overrides: [
      deviceCapabilitiesProvider.overrideWithValue(
          DeviceCapabilities(const {DeviceCapability.autoIPoE})),
      uspClientProvider.overrideWithValue(usp),
      autoIPoEServiceProvider.overrideWithValue(AutoIPoEService(usp)),
    ]);
    container.listen(autoIPoEPageProvider, (_, __) {});
    return container;
  }

  Future<List<String>> render(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: _theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: UspIpv4Section(state: _ipoeForm, isEditing: false),
          ),
        ),
      ),
    ));
    await settle(tester);
    return screenOf(tester, find.byType(UspIpv4Section));
  }

  Future<void> tearDownTree(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  }

  group('what the IPv4 section shows for each Status the router reports', () {
    for (final MapEntry(key: name, value: c) in _cases.entries) {
      testWidgets(name, (tester) async {
        SharedPreferences.setMockInitialValues({
          if (c.reset != null)
            _storageKey: jsonEncode({'requestId': _id, 'reset': c.reset}),
        });
        leaves = _leaves(c);
        final container = containerFor();
        final screen = await render(tester, container);
        await tearDownTree(tester, container);
        pin('screen', name, screen);
      });
    }

    testWidgets('a running request, then a Status read fails', (tester) async {
      SharedPreferences.setMockInitialValues({
        _storageKey: jsonEncode({'requestId': _id, 'reset': false}),
      });
      leaves = _leaves(_apply(_running('ApplyingNetwork')));
      final container = containerFor();
      await render(tester, container);
      when(() => usp.get(any(), fresh: any(named: 'fresh')))
          .thenThrow(const ConnectivityError());
      await container.read(autoIPoEDataProvider.notifier).refresh();
      await settle(tester);
      final screen = screenOf(tester, find.byType(UspIpv4Section));
      await tearDownTree(tester, container);
      pin('screen', 'a running request, then a Status read fails', screen);
    });
  });

  group('what the IPv4 section shows when the router refuses an Apply', () {
    for (final error in _rejections) {
      final name = 'refused: ${error ?? 'no error given'}';
      testWidgets(name, (tester) async {
        SharedPreferences.setMockInitialValues({});
        leaves =
            _leaves((status: _idle, settings: _settingsDisabled, reset: null));
        receipt = {
          'accepted': false,
          if (error != null) 'error': error,
        };
        final container = containerFor();
        await render(tester, container);
        await container.read(autoIPoEPageProvider.notifier).saveForPnp();
        await settle(tester);
        final screen = screenOf(tester, find.byType(UspIpv4Section));
        final sent = verify(() => usp.operate(
              captureAny(),
              args: any(named: 'args'),
              retryOnAuthFailure: any(named: 'retryOnAuthFailure'),
              redactArguments: any(named: 'redactArguments'),
            )).captured;
        await tearDownTree(tester, container);
        pin('screen', name, [...screen, 'sent: ${sent.join(', ')}']);
      });
    }
  });

  group('what PnP concludes about the Internet from each Status', () {
    for (final MapEntry(key: name, value: c) in _cases.entries) {
      if (c.status['isCurrentWANType'] != true) continue;
      test(name, () async {
        SharedPreferences.setMockInitialValues({});
        leaves = _leaves(c);
        final pnp = PnpService(usp, fetchAutoIPoE: AutoIPoEService(usp).fetch);
        pin('internet', name, [
          '${await pnp.checkInternetConnected()}',
        ]);
      });
    }
  });

  group('what checking an interrupted setup does with the remembered request',
      () {
    // Another request is running, so this browser's is pending and the page
    // offers to check it. Each case is what ResolvePending() answers.
    final terminalOf = <String, dynamic>{
      'isBusy': false,
      'exitCode': 0,
      'terminalResult': _terminal('completed', 0, 'Completed', verified: true),
    };
    final resolutions = <String, Map<String, dynamic>>{
      'fenced: never seen, refused for good': {
        'accepted': false,
        'cancelled': true,
      },
      'refused, not fenced': {
        'accepted': false,
        'cancelled': false,
        'error': 'ErrorAlreadyRunning',
      },
      'accepted, its terminal result proves it ended': {
        'accepted': true,
        'cancelled': false,
        'status': terminalOf,
      },
      'accepted, terminal exit code not the receipt\'s': {
        'accepted': true,
        'cancelled': false,
        'status': {
          ...terminalOf,
          'terminalResult': _terminal('failed', 1, 'ProcessFailed'),
        },
      },
      'refused with exit 0 and a failed terminal result': {
        'accepted': false,
        'cancelled': false,
        'error': 'ErrorProviderUnavailable',
        'status': {
          'isBusy': false,
          'exitCode': 0,
          'terminalResult': _terminal('failed', 0, 'ProviderUnavailable'),
        },
      },
      'refused Apply whose preparation failed': {
        'accepted': false,
        'cancelled': false,
        'error': 'ErrorProviderUnavailable',
        'status': {
          'isBusy': false,
          'exitCode': 1,
          'terminalResult': _terminal('failed', 1, 'ProviderUnavailable'),
        },
      },
    };
    for (final MapEntry(key: name, value: answer) in resolutions.entries) {
      testWidgets(name, (tester) async {
        SharedPreferences.setMockInitialValues({
          _storageKey: jsonEncode({'requestId': _id, 'reset': false}),
        });
        leaves =
            _leaves(_apply(_running('ApplyingNetwork', requestId: _otherId)));
        receipt = answer;
        final container = containerFor();
        await render(tester, container);
        await tester.tap(find.text('Check interrupted setup'));
        await settle(tester);
        final screen = screenOf(tester, find.byType(UspIpv4Section));
        final prefs = await SharedPreferences.getInstance();
        final sent = verify(() => usp.operate(
              captureAny(),
              args: any(named: 'args'),
              retryOnAuthFailure: any(named: 'retryOnAuthFailure'),
              redactArguments: any(named: 'redactArguments'),
            )).captured;
        await tearDownTree(tester, container);
        pin('resolve', name, [
          'remembered: ${prefs.getString(_storageKey) != null}',
          'sent: ${sent.join(', ')}',
          ...screen,
        ]);
      });
    }
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Compares [actual] with what the base showed for [kind] / [name].
void pin(String kind, String name, List<String> actual) {
  final expected = _expected[kind]?[name];
  expect(expected, isNotNull, reason: 'no expectation for $kind / $name');
  expect(actual, expected);
}

// Read from a run on the base (e95d8873b). A case missing here fails.
const _expected = <String, Map<String, List<String>>>{
  'resolve': {
    'refused with exit 0 and a failed terminal result': [
      'remembered: true',
      'sent: Device.X_LINKSYS_AutoIPoE.ResolvePending()',
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 1 of 5',
      'Checking your IPv6 connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'fenced: never seen, refused for good': [
      'remembered: false',
      'sent: Device.X_LINKSYS_AutoIPoE.ResolvePending()',
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Show IPoE log',
    ],
    'refused, not fenced': [
      'remembered: true',
      'sent: Device.X_LINKSYS_AutoIPoE.ResolvePending()',
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 1 of 5',
      'Checking your IPv6 connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'accepted, its terminal result proves it ended': [
      'remembered: false',
      'sent: Device.X_LINKSYS_AutoIPoE.ResolvePending()',
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Show IPoE log',
    ],
    'accepted, terminal exit code not the receipt\'s': [
      'remembered: true',
      'sent: Device.X_LINKSYS_AutoIPoE.ResolvePending()',
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 1 of 5',
      'Checking your IPv6 connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'refused Apply whose preparation failed': [
      'remembered: false',
      'sent: Device.X_LINKSYS_AutoIPoE.ResolvePending()',
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Show IPoE log',
    ],
  },
  'screen': {
    'completed, MAP-E': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Active',
      'Current VNE',
      'v6plus',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Internet connection is ready.',
      'Show IPoE log',
    ],
    'completed, DHCPAuto under Auto': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Active',
      'Current VNE',
      'v6plus',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Internet connection is ready.',
      'Show IPoE log',
    ],
    'DHCPAuto under a static mode': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Active',
      'Current VNE',
      'v6plus',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'IPoE setup error',
      'IPoE setup could not be completed. Your entries have been kept so you can review them and try again.',
      'Show IPoE log',
    ],
    'completed, Internet not verified at top level': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Active',
      'Current VNE',
      'v6plus',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'IPoE setup error',
      'IPoE setup could not be completed. Your entries have been kept so you can review them and try again.',
      'Show IPoE log',
    ],
    'completed, terminal result not verified': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Active',
      'Current VNE',
      'v6plus',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Completing IPoE setup',
      'Auto-IPoE is waiting for IPv6 WAN readiness and tunnel validation. This can take a few minutes after the network and WiFi restart.',
      'Show IPoE log',
    ],
    'completed, apply state not Active': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Current VNE',
      'v6plus',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'IPoE setup error',
      'IPoE setup could not be completed. Your entries have been kept so you can review them and try again.',
      'Show IPoE log',
    ],
    'busy (75)': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Completing IPoE setup',
      'Auto-IPoE is waiting for IPv6 WAN readiness and tunnel validation. This can take a few minutes after the network and WiFi restart.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'terminal result busy, exit 1 at top level': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Completing IPoE setup',
      'Auto-IPoE is waiting for IPv6 WAN readiness and tunnel validation. This can take a few minutes after the network and WiFi restart.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'exit 75 without a terminal result': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Completing IPoE setup',
      'Auto-IPoE is waiting for IPv6 WAN readiness and tunnel validation. This can take a few minutes after the network and WiFi restart.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'retry scheduled': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Provider recovery is scheduled',
      'Your ISP settings are not available yet. Auto-IPoE scheduled another automatic provider attempt; your entries are still available.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'failed: ConnectivityFailed': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'IPoE setup needs another attempt',
      'The previous setup attempt ended before IPoE became active. Your entries are still available.',
      'Show IPoE log',
    ],
    'failed: ProviderUnavailable': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Check your ISP settings',
      'The provider-specific IPoE settings could not be accepted. Check the highlighted settings and the information supplied by your ISP.',
      'Show IPoE log',
    ],
    'failed: WaitingForIPv6': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'IPoE setup error',
      'IPoE setup could not be completed. Your entries have been kept so you can review them and try again.',
      'Show IPoE log',
    ],
    'failed: DADDuplicate': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'IPoE setup needs another attempt',
      'The previous setup attempt ended before IPoE became active. Your entries are still available.',
      'Show IPoE log',
    ],
    'failed: ProcessFailed': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'IPoE setup error',
      'IPoE setup could not be completed. Your entries have been kept so you can review them and try again.',
      'Show IPoE log',
    ],
    'failed: InvalidBIGLOBEStaticIPSettings': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'BIGLOBE IPIP (HB46PP)',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'User ID',
      '-',
      'Password',
      '-',
      'Check your IPoE settings',
      'Some required IPoE settings are missing or invalid. Review the highlighted section and try again.',
      'Show IPoE log',
    ],
    'failed: MissingV6PlusStaticIPSettings': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'v6 Plus Static IP',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'BR IPv6 Address',
      '-',
      'Interface ID',
      '-',
      'IPv4 Global Address',
      '-',
      'User ID',
      '-',
      'Password',
      '-',
      'Check your IPoE settings',
      'Some required IPoE settings are missing or invalid. Review the highlighted section and try again.',
      'Show IPoE log',
    ],
    'failed: MissingTransixStaticIPSettings under Auto': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Check your IPoE settings',
      'Some required IPoE settings are missing or invalid. Review the highlighted section and try again.',
      'Show IPoE log',
    ],
    'failed: a reason the app does not know': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'IPoE setup could not finish',
      'The router could not apply the IPoE configuration. Your entries are still available; review them and try again.',
      'Show IPoE log',
    ],
    'failed: exit 1 with a completed terminal result': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Active',
      'Current VNE',
      'v6plus',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'IPoE setup error',
      'IPoE setup could not be completed. Your entries have been kept so you can review them and try again.',
      'Show IPoE log',
    ],
    'legacy firmware: failed': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Failed',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Completing IPoE setup',
      'Auto-IPoE is waiting for IPv6 WAN readiness and tunnel validation. This can take a few minutes after the network and WiFi restart.',
      'Show IPoE log',
    ],
    'legacy firmware: completed': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Active',
      'Current VNE',
      'v6plus',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Completing IPoE setup',
      'Auto-IPoE is waiting for IPv6 WAN readiness and tunnel validation. This can take a few minutes after the network and WiFi restart.',
      'Show IPoE log',
    ],
    'running: Detecting': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 1 of 5',
      'Checking your IPv6 connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'running: Provisioning': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 2 of 5',
      'Getting Internet settings from your ISP…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'running: ApplyingNetwork': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 3 of 5',
      'Applying Internet settings… Your network may briefly restart.',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'running: ValidatingTunnel': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 4 of 5',
      'Testing the new Internet connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'running: CheckingInternet, attempt 2 of 5': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 4 of 5',
      'Testing the new Internet connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'running: CheckingInternet, attempt past the total': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 4 of 5',
      'Testing the new Internet connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'running: RetryScheduled': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 2 of 5',
      'Getting Internet settings from your ISP…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'running: Completed but not yet verified': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 4 of 5',
      'Testing the new Internet connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'running: legacy phase token applying_network': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 3 of 5',
      'Applying Internet settings… Your network may briefly restart.',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'running: no phase': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 1 of 5',
      'Checking your IPv6 connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'another request is running': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 1 of 5',
      'Checking your IPv6 connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'not busy, no exit code yet': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Active',
      'Current VNE',
      'v6plus',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Checking IPoE status…',
      'Step 5 of 5',
      'Testing the new Internet connection…',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Continue Checking only checks the current operation; it does not apply the settings again.',
      'Continue Checking',
      'Show IPoE log',
    ],
    'reset completed': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'Disabled',
      'Show IPoE log',
    ],
    'reset: lastResult is not ResetCompleted': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'Completing IPoE setup',
      'Auto-IPoE is waiting for IPv6 WAN readiness and tunnel validation. This can take a few minutes after the network and WiFi restart.',
      'Show IPoE log',
    ],
    'reset: terminal result names the Apply': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'Completing IPoE setup',
      'Auto-IPoE is waiting for IPv6 WAN readiness and tunnel validation. This can take a few minutes after the network and WiFi restart.',
      'Show IPoE log',
    ],
    'reset failed': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'Completing IPoE setup',
      'Auto-IPoE is waiting for IPv6 WAN readiness and tunnel validation. This can take a few minutes after the network and WiFi restart.',
      'Show IPoE log',
    ],
    'no request remembered, IPoE active': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Active',
      'Current VNE',
      'v6plus',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Show IPoE log',
    ],
    'a running request, then a Status read fails': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Applying',
      'IPv6 Controls',
      'Managed by Auto-IPoE',
      'Details',
      'No additional parameters',
      'Cannot reach the router. Please check your connection.',
      'Show IPoE log',
    ],
    'refused: ErrorAlreadyRunning': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'Completing IPoE setup',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Auto-IPoE is waiting for IPv6 WAN readiness and tunnel validation. This can take a few minutes after the network and WiFi restart.',
      'Show IPoE log',
      'sent: Device.X_LINKSYS_AutoIPoE.Apply()',
    ],
    'refused: no error given': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'IPoE setup error',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'IPoE setup could not be completed. Your entries have been kept so you can review them and try again.',
      'Show IPoE log',
      'sent: Device.X_LINKSYS_AutoIPoE.Apply()',
    ],
    'refused: InvalidMode': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'Check your IPoE settings',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Some required IPoE settings are missing or invalid. Review the highlighted section and try again.',
      'Show IPoE log',
      'sent: Device.X_LINKSYS_AutoIPoE.Apply()',
    ],
    'refused: MissingBIGLOBEStaticIPSettings': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'Check your IPoE settings',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Some required IPoE settings are missing or invalid. Review the highlighted section and try again.',
      'Show IPoE log',
      'sent: Device.X_LINKSYS_AutoIPoE.Apply()',
    ],
    'refused: ErrorRequiredParameter': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'Check your IPoE settings',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'Some required IPoE settings are missing or invalid. Review the highlighted section and try again.',
      'Show IPoE log',
      'sent: Device.X_LINKSYS_AutoIPoE.Apply()',
    ],
    'refused: ErrorSomethingNew': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'IPoE setup error',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'IPoE setup could not be completed. Your entries have been kept so you can review them and try again.',
      'Show IPoE log',
      'sent: Device.X_LINKSYS_AutoIPoE.Apply()',
    ],
    'refused: ErrorTimeout': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'IPoE setup needs another attempt',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'The previous setup attempt ended before IPoE became active. Your entries are still available.',
      'Show IPoE log',
      'sent: Device.X_LINKSYS_AutoIPoE.Apply()',
    ],
    'refused: ConnectivityFailed': [
      'icon:language',
      'IPv4 Connection',
      'Connection Type',
      'IPoE',
      'IPoE Mode',
      'Auto',
      'Apply State',
      'Idle',
      'Details',
      'No additional parameters',
      'IPoE setup needs another attempt',
      'Check whether setup started. If it did not start, return to the settings safely. An active setup will continue.',
      'Check interrupted setup',
      'The previous setup attempt ended before IPoE became active. Your entries are still available.',
      'Show IPoE log',
      'sent: Device.X_LINKSYS_AutoIPoE.Apply()',
    ],
  },
  'internet': {
    'completed, MAP-E': [
      'true',
    ],
    'completed, DHCPAuto under Auto': [
      'true',
    ],
    'DHCPAuto under a static mode': [
      'false',
    ],
    'completed, Internet not verified at top level': [
      'false',
    ],
    'completed, terminal result not verified': [
      'false',
    ],
    'completed, apply state not Active': [
      'false',
    ],
    'busy (75)': [
      'false',
    ],
    'terminal result busy, exit 1 at top level': [
      'false',
    ],
    'exit 75 without a terminal result': [
      'false',
    ],
    'retry scheduled': [
      'false',
    ],
    'failed: ConnectivityFailed': [
      'false',
    ],
    'failed: ProviderUnavailable': [
      'false',
    ],
    'failed: WaitingForIPv6': [
      'false',
    ],
    'failed: DADDuplicate': [
      'false',
    ],
    'failed: ProcessFailed': [
      'false',
    ],
    'failed: InvalidBIGLOBEStaticIPSettings': [
      'false',
    ],
    'failed: MissingV6PlusStaticIPSettings': [
      'false',
    ],
    'failed: MissingTransixStaticIPSettings under Auto': [
      'false',
    ],
    'failed: a reason the app does not know': [
      'false',
    ],
    'failed: exit 1 with a completed terminal result': [
      'true',
    ],
    'legacy firmware: failed': [
      'false',
    ],
    'legacy firmware: completed': [
      'false',
    ],
    'running: Detecting': [
      'false',
    ],
    'running: Provisioning': [
      'false',
    ],
    'running: ApplyingNetwork': [
      'false',
    ],
    'running: ValidatingTunnel': [
      'false',
    ],
    'running: CheckingInternet, attempt 2 of 5': [
      'false',
    ],
    'running: CheckingInternet, attempt past the total': [
      'false',
    ],
    'running: RetryScheduled': [
      'false',
    ],
    'running: Completed but not yet verified': [
      'false',
    ],
    'running: legacy phase token applying_network': [
      'false',
    ],
    'running: no phase': [
      'false',
    ],
    'another request is running': [
      'false',
    ],
    'not busy, no exit code yet': [
      'true',
    ],
    'reset completed': [
      'false',
    ],
    'reset: lastResult is not ResetCompleted': [
      'false',
    ],
    'reset: terminal result names the Apply': [
      'false',
    ],
    'reset failed': [
      'false',
    ],
    'no request remembered, IPoE active': [
      'true',
    ],
  },
};
