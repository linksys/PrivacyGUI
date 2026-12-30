// #2170 — characterization of the manual ping, traceroute and NSLookup tools,
// from the router's Operate answer to the screen.
//
// THE DECISION GUARDED. #2170 moves the Operate results out of the USP layer:
// the tools' state will hold page models, built by a feature service, instead
// of `PingResult` / `TracerouteResult` / `NsLookupResult` from
// `lib/core/usp/models/operate_result.dart`. What a support engineer reads must
// not change while that moves: every text and icon below the Run button, the
// arguments each Operate is sent with, and the one diagnostic session the tools
// hold and give back.
//
// WHY THIS TEST TYPE. A mocked `SseOperationAwaiter` answers (see
// `test/util/diagnostics_seam.dart`); the executor, the scope service, the
// notifier and the view run for real, and the Run button is tapped.
//
// Not tagged `ui`: the two CI jobs exclude `golden||loc||ui`.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/services/network_diagnostics_executor.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/manual_tools_state.dart';
import 'package:privacy_gui/page/unified_diagnostics/providers/manual_tools_notifier.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/widgets/diagnostic_manual_tools_view.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';

import '../../../util/diagnostics_seam.dart';

void main() {
  late AppLocalizations loc;
  late DiagnosticsRouter router;

  setUpAll(() async {
    loc = await AppLocalizations.delegate.load(const Locale('en'));
  });

  /// Whether the tools are on screen; the provider scope stays either way.
  late ValueNotifier<bool> shown;

  setUp(() {
    router = DiagnosticsRouter();
    shown = ValueNotifier(true);
  });

  Future<ProviderContainer> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(overrides: [
      networkDiagnosticsExecutorProvider
          .overrideWithValue(NetworkDiagnosticsExecutor(router.awaiter)),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeJsonConfig.defaultConfig().createLightTheme(),
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (context, on, _) => on
                ? const SingleChildScrollView(
                    child: DiagnosticManualToolsView())
                : const SizedBox(),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return container;
  }

  ManualToolsNotifier notifierOf(ProviderContainer c) =>
      c.read(manualToolsProvider.notifier);

  /// Everything from the Run button down: the running line, an error, and the
  /// result card.
  List<String> belowRun(WidgetTester tester, String runLabel) {
    final all = screenOf(tester, find.byType(DiagnosticManualToolsView));
    return all.sublist(all.indexOf(runLabel));
  }

  /// Types [host] (and [dnsServer]), switches to [tab], and taps Run.
  Future<List<String>> run(
    WidgetTester tester,
    DiagnosticType tab, {
    required String host,
    String? dnsServer,
    int? pingCount,
    int? maxHops,
  }) async {
    final container = await pump(tester);
    final n = notifierOf(container);
    n.switchTab(tab);
    n.updateHost(host);
    if (dnsServer != null) n.updateDnsServer(dnsServer);
    if (pingCount != null) n.updatePingCount(pingCount);
    if (maxHops != null) n.updateMaxHops(maxHops);
    await tester.pumpAndSettle();
    final label = switch (tab) {
      DiagnosticType.ping => loc.runPing,
      DiagnosticType.traceroute => loc.runTraceroute,
      DiagnosticType.nsLookup => loc.runNsLookup,
    };
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    return belowRun(tester, label);
  }

  group('ping', () {
    testWidgets('the page before anything has run', (tester) async {
      await pump(tester);
      expect(screenOf(tester, find.byType(DiagnosticManualToolsView)), [
        'Run network diagnostics from your router to test connectivity',
        'Ping',
        'Traceroute',
        'NS Lookup',
        'Target Host',
        'e.g. 8.8.8.8 or google.com',
        'Packet Count',
        '3',
        '5',
        '10',
        'Run Ping',
      ]);
      expect(router.calls, []);
    });

    testWidgets('every echo answered', (tester) async {
      router.answer = (command, args) => pingAnswer(count: 4, avg: 12);
      final shown = await run(tester, DiagnosticType.ping,
          host: 'example.com', pingCount: 4);
      expect(shown, [
        'Run Ping',
        'icon:check_circle',
        'Ping example.com',
        'Avg',
        '12ms',
        'Min',
        '10ms',
        'Max',
        '15ms',
        'Success: ',
        '4/4',
        '(100%)',
      ]);
      expect(router.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=example.com NumberOfRepetitions=4 timeout=30s',
      ]);
    });

    testWidgets('some echoes lost', (tester) async {
      router.answer = (command, args) => pingAnswer(count: 3, lost: 1, avg: 40);
      expect(await run(tester, DiagnosticType.ping, host: '192.168.1.1'), [
        'Run Ping',
        'icon:check_circle',
        'Ping 192.168.1.1',
        'Avg',
        '40ms',
        'Min',
        '38ms',
        'Max',
        '43ms',
        'Success: ',
        '2/3',
        '(67%)',
      ]);
    });

    testWidgets('every echo lost, with the firmware placeholders',
        (tester) async {
      router.answer = (command, args) => const Ran({
            'Status': 'Complete',
            'SuccessCount': '0',
            'FailureCount': '3',
            'AverageResponseTime': '0',
            'MinimumResponseTime': '9999',
            'MaximumResponseTime': '0',
          });
      expect(await run(tester, DiagnosticType.ping, host: '10.0.0.9'), [
        'Run Ping',
        'icon:check_circle',
        'Ping 10.0.0.9',
        'Success: ',
        '0/3',
        '(0%)',
      ]);
    });

    testWidgets('a host name that does not resolve', (tester) async {
      router.answer = (command, args) => const Ran({
            'Status': 'Error_CannotResolveHostName',
            'SuccessCount': '0',
            'FailureCount': '0',
          });
      expect(await run(tester, DiagnosticType.ping, host: 'no-such.example'), [
        'Run Ping',
        'icon:error',
        'Ping no-such.example',
        'The router could not resolve this host name.',
        'Success: ',
        '0/0',
        '(0%)',
      ]);
    });

    testWidgets('another failed status', (tester) async {
      router.answer = (command, args) => const Ran({
            'Status': 'Error_Internal',
            'SuccessCount': '0',
            'FailureCount': '0',
          });
      expect(await run(tester, DiagnosticType.ping, host: 'example.com'), [
        'Run Ping',
        'icon:error',
        'Ping example.com',
        'The router could not complete the ping.',
        'Success: ',
        '0/0',
        '(0%)',
      ]);
    });

    testWidgets('a run that completed with no output at all', (tester) async {
      router.answer = (command, args) => const Ran({});
      expect(await run(tester, DiagnosticType.ping, host: 'example.com'), [
        'Run Ping',
        'icon:check_circle',
        'Ping example.com',
        'Success: ',
        '0/0',
        '(0%)',
      ]);
    });

    testWidgets('the router refuses the command', (tester) async {
      router.answer = (command, args) =>
          const Refused(code: '7004', message: 'Invalid Host');
      expect(await run(tester, DiagnosticType.ping, host: 'example.com'), [
        'Run Ping',
        'icon:error',
        'Ping example.com',
        'The router could not complete the ping.',
        'Success: ',
        '0/0',
        '(0%)',
      ]);
    });

    testWidgets('no answer in time', (tester) async {
      router.answer = (command, args) => const TimedOut();
      expect(await run(tester, DiagnosticType.ping, host: 'example.com'), [
        'Run Ping',
        'icon:error_outline',
        'The operation timed out. Please try again.',
      ]);
    });

    testWidgets('while it runs, and once it answers', (tester) async {
      final held = Held();
      router.answer = (command, args) => held;
      final container = await pump(tester);
      notifierOf(container).updateHost('example.com');
      await tester.pumpAndSettle();
      await tester.tap(find.text(loc.runPing));
      await tester.pump();
      await tester.pump();
      expect(belowRun(tester, loc.runPing), [
        'Run Ping',
        'Pinging example.com...',
      ]);
      held.release(pingAnswer());
      await tester.pumpAndSettle();
      expect(belowRun(tester, loc.runPing), [
        'Run Ping',
        'icon:check_circle',
        'Ping example.com',
        'Avg',
        '12ms',
        'Min',
        '10ms',
        'Max',
        '15ms',
        'Success: ',
        '3/3',
        '(100%)',
      ]);
    });
  });

  group('traceroute', () {
    testWidgets('a route of three hops, one of them silent', (tester) async {
      router.answer = (command, args) => const Ran({
            'Status': 'Complete',
            'ResponseTime': '30',
            'RouteHopsNumberOfEntries': '3',
            'RouteHops.1.Host': 'router.lan',
            'RouteHops.1.HostAddress': '192.168.1.1',
            'RouteHops.1.ErrorCode': '0',
            'RouteHops.1.RTTimes': '1,2,3',
            'RouteHops.2.Host': '',
            'RouteHops.2.HostAddress': '',
            'RouteHops.2.ErrorCode': '0',
            'RouteHops.2.RTTimes': '',
            'RouteHops.3.Host': 'dns.google',
            'RouteHops.3.HostAddress': '8.8.8.8',
            'RouteHops.3.ErrorCode': '0',
            'RouteHops.3.RTTimes': '12,14,16',
          });
      final shown = await run(tester, DiagnosticType.traceroute,
          host: '8.8.8.8', maxHops: 15);
      expect(shown, [
        'Run Traceroute',
        'icon:check_circle',
        'Traceroute to 8.8.8.8',
        '3 hops',
        '#',
        'Host',
        'IP',
        'Avg RTT',
        '1',
        'router.lan',
        '192.168.1.1',
        '2ms',
        '2',
        '*',
        '*',
        '*',
        '3',
        'dns.google',
        '8.8.8.8',
        '14ms',
      ]);
      expect(router.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'TraceRoute() Host=8.8.8.8 MaxHopCount=15 NumberOfTries=1 Timeout=2000 timeout=120s',
      ]);
    });

    testWidgets('a route that did not complete', (tester) async {
      router.answer = (command, args) => const Ran({
            'Status': 'Error_MaxHopCountExceeded',
            'RouteHops.1.Host': '',
            'RouteHops.1.HostAddress': '192.168.1.1',
            'RouteHops.1.RTTimes': '2',
          });
      expect(
          await run(tester, DiagnosticType.traceroute, host: '203.0.113.9'), [
        'Run Traceroute',
        'icon:error',
        'Traceroute to 203.0.113.9',
        '1 hops',
        '#',
        'Host',
        'IP',
        'Avg RTT',
        '1',
        '*',
        '192.168.1.1',
        '2ms',
      ]);
    });

    testWidgets('the router refuses the command', (tester) async {
      router.answer = (command, args) =>
          const Refused(code: '7022', message: 'Command failure');
      expect(await run(tester, DiagnosticType.traceroute, host: '8.8.8.8'), [
        'Run Traceroute',
        'icon:error',
        'Traceroute to 8.8.8.8',
        '0 hops',
        '#',
        'Host',
        'IP',
        'Avg RTT',
      ]);
    });

    testWidgets('no answer in time', (tester) async {
      router.answer = (command, args) => const TimedOut();
      expect(await run(tester, DiagnosticType.traceroute, host: '8.8.8.8'), [
        'Run Traceroute',
        'icon:error_outline',
        'The operation timed out. Please try again.',
      ]);
    });
  });

  group('NSLookup', () {
    testWidgets('two answers, through the router\'s own DNS', (tester) async {
      router.answer = (command, args) => const Ran({
            'Status': 'Complete',
            'SuccessCount': '2',
            'ResultNumberOfEntries': '2',
            'Result.1.Status': 'Success',
            'Result.1.AnswerType': 'NonAuthoritative',
            'Result.1.HostNameReturned': 'www.google.com',
            'Result.1.IPAddresses': '142.250.72.4, 142.250.72.5',
            'Result.1.DNSServerIP': '192.168.1.1',
            'Result.1.ResponseTime': '23',
            'Result.2.Status': 'Success',
            'Result.2.AnswerType': 'NonAuthoritative',
            'Result.2.HostNameReturned': 'www.google.com',
            'Result.2.IPAddresses': '2607:f8b0:4005:80b::2004',
            'Result.2.DNSServerIP': '192.168.1.1',
            'Result.2.ResponseTime': '25',
          });
      final shown =
          await run(tester, DiagnosticType.nsLookup, host: 'www.google.com');
      expect(shown, [
        'Run NS Lookup',
        'icon:check_circle',
        'NS Lookup www.google.com',
        'Complete',
        '#',
        'IPs',
        'DNS Server',
        'RT',
        '1',
        '142.250.72.4, 142.250.72.5',
        '192.168.1.1',
        '23ms',
        '2',
        '2607:f8b0:4005:80b::2004',
        '192.168.1.1',
        '25ms',
      ]);
      expect(router.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'NSLookupDiagnostics() HostName=www.google.com timeout=30s',
      ]);
    });

    testWidgets('through a DNS server the user names', (tester) async {
      router.answer = (command, args) => const Ran({
            'Status': 'Complete',
            'SuccessCount': '1',
            'Result.1.Status': 'Success',
            'Result.1.AnswerType': 'Authoritative',
            'Result.1.HostNameReturned': 'example.com',
            'Result.1.IPAddresses': '93.184.216.34',
            'Result.1.DNSServerIP': '9.9.9.9',
            'Result.1.ResponseTime': '610',
          });
      final shown = await run(tester, DiagnosticType.nsLookup,
          host: 'example.com', dnsServer: '  9.9.9.9 ');
      expect(shown, [
        'Run NS Lookup',
        'icon:check_circle',
        'NS Lookup example.com',
        'Complete',
        '#',
        'IPs',
        'DNS Server',
        'RT',
        '1',
        '93.184.216.34',
        '9.9.9.9',
        '610ms',
      ]);
      expect(router.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'NSLookupDiagnostics() HostName=example.com DNSServer=9.9.9.9 timeout=30s',
      ]);
    });

    testWidgets('a name that does not resolve', (tester) async {
      router.answer = (command, args) => const Ran({
            'Status': 'Error_HostNameNotResolved',
            'SuccessCount': '0',
            'Result.1.Status': 'Error_HostNameNotResolved',
            'Result.1.AnswerType': 'None',
            'Result.1.HostNameReturned': '',
            'Result.1.IPAddresses': '',
            'Result.1.DNSServerIP': '192.168.1.1',
            'Result.1.ResponseTime': '5',
          });
      expect(
          await run(tester, DiagnosticType.nsLookup, host: 'no-such.example'), [
        'Run NS Lookup',
        'icon:error',
        'NS Lookup no-such.example',
        'Error_HostNameNotResolved',
        '#',
        'IPs',
        'DNS Server',
        'RT',
        '1',
        '*',
        '192.168.1.1',
        '5ms',
      ]);
    });

    testWidgets('no answers returned at all', (tester) async {
      router.answer = (command, args) =>
          const Ran({'Status': 'Complete', 'SuccessCount': '0'});
      expect(await run(tester, DiagnosticType.nsLookup, host: 'example.com'), [
        'Run NS Lookup',
        'icon:error',
        'NS Lookup example.com',
        'Complete',
        'No answers returned.',
      ]);
    });

    testWidgets('the router refuses the command', (tester) async {
      router.answer =
          (command, args) => const Refused(message: 'not permitted');
      expect(await run(tester, DiagnosticType.nsLookup, host: 'example.com'), [
        'Run NS Lookup',
        'icon:error',
        'NS Lookup example.com',
        'Error',
        'No answers returned.',
      ]);
    });

    testWidgets('no answer in time', (tester) async {
      router.answer = (command, args) => const TimedOut();
      expect(await run(tester, DiagnosticType.nsLookup, host: 'example.com'), [
        'Run NS Lookup',
        'icon:error_outline',
        'The operation timed out. Please try again.',
      ]);
    });
  });

  testWidgets(
      'one diagnostic session serves every run, and is given back when the '
      'tools close', (tester) async {
    router.answer = (command, args) => switch (command) {
          'IPPing()' => pingAnswer(),
          'TraceRoute()' => const Ran(
              {'Status': 'Complete', 'RouteHops.1.HostAddress': '1.1.1.1'}),
          _ => const Ran({'Status': 'Complete'}),
        };
    final container = await pump(tester);
    final n = notifierOf(container);
    n.updateHost('example.com');
    await tester.pumpAndSettle();
    await tester.tap(find.text(loc.runPing));
    await tester.pumpAndSettle();
    n.switchTab(DiagnosticType.traceroute);
    n.updateHost('1.1.1.1');
    await tester.pumpAndSettle();
    await tester.tap(find.text(loc.runTraceroute));
    await tester.pumpAndSettle();
    n.switchTab(DiagnosticType.nsLookup);
    n.updateHost('example.com');
    await tester.pumpAndSettle();
    await tester.tap(find.text(loc.runNsLookup));
    await tester.pumpAndSettle();

    shown.value = false;
    await tester.pumpAndSettle();
    expect(router.calls, [
      'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
      'IPPing() Host=example.com NumberOfRepetitions=3 timeout=30s',
      'TraceRoute() Host=1.1.1.1 MaxHopCount=30 NumberOfTries=1 Timeout=2000 timeout=120s',
      'NSLookupDiagnostics() HostName=example.com timeout=30s',
      'end',
    ]);
  });
  // #2189 — each Status the router reports for each tool, before deciding
  // "completed", "did not resolve" and "answered" moves from the page models
  // into the services. Everything below the Run button is pinned.
  group('#2189 — each Status the router reports', () {
    for (final status in _pingStatuses) {
      testWidgets('ping Status "$status"', (tester) async {
        router.answer = (command, args) => Ran({
              'Status': status,
              'SuccessCount': '2',
              'FailureCount': '1',
              'AverageResponseTime': '12',
              'MinimumResponseTime': '10',
              'MaximumResponseTime': '15',
            });
        final shown =
            await run(tester, DiagnosticType.ping, host: 'example.com');
        expect(shown, _shown['ping $status']);
      });
    }

    for (final status in _tracerouteStatuses) {
      testWidgets('traceroute Status "$status"', (tester) async {
        router.answer = (command, args) => Ran({
              'Status': status,
              'ResponseTime': '30',
              'RouteHopsNumberOfEntries': '1',
              'RouteHops.1.Host': 'router.lan',
              'RouteHops.1.HostAddress': '192.168.1.1',
              'RouteHops.1.ErrorCode': '0',
              'RouteHops.1.RTTimes': '1,2,3',
            });
        final shown = await run(tester, DiagnosticType.traceroute,
            host: '8.8.8.8', maxHops: 15);
        expect(shown, _shown['traceroute $status']);
      });
    }

    for (final (status, answer) in _nsLookupCases) {
      testWidgets('NSLookup Status "$status", answer Status "$answer"',
          (tester) async {
        router.answer = (command, args) => Ran({
              'Status': status,
              'SuccessCount': '1',
              'ResultNumberOfEntries': '1',
              'Result.1.Status': answer,
              'Result.1.AnswerType': 'NonAuthoritative',
              'Result.1.HostNameReturned': 'www.google.com',
              'Result.1.IPAddresses': '142.250.72.4',
              'Result.1.DNSServerIP': '192.168.1.1',
              'Result.1.ResponseTime': '23',
            });
        final shown =
            await run(tester, DiagnosticType.nsLookup, host: 'www.google.com');
        expect(shown, _shown['nslookup $status $answer']);
      });
    }
  });
}

/// TR-181's `IPPing()` statuses, one in the wrong case, and an empty one.
const _pingStatuses = [
  'Complete',
  'Error_CannotResolveHostName',
  'Error_Internal',
  'Error_Other',
  'complete',
  '',
];

/// TR-181's `TraceRoute()` statuses, one in the wrong case, and an empty one.
const _tracerouteStatuses = [
  'Complete',
  'Error_CannotResolveHostName',
  'Error_MaxHopCountExceeded',
  'Error_Internal',
  'Error_Other',
  'complete',
  '',
];

/// `NSLookupDiagnostics()`'s overall status, and its one answer's status.
const _nsLookupCases = [
  ('Complete', 'Success'),
  ('Success', 'Success'),
  ('Error_DNSServerNotResolved', 'Success'),
  ('Error_Internal', 'Success'),
  ('Error_Other', 'Success'),
  ('complete', 'Success'),
  ('', 'Success'),
  ('Complete', 'Error_HostNameNotResolved'),
  ('Complete', 'Error_Timeout'),
  ('Complete', 'Error_DNSServerNotAvailable'),
  ('Complete', 'Error_Other'),
  ('Complete', 'success'),
  ('Complete', ''),
];

// Read from a run on the base (1f8098526). A case missing here fails.
const _shown = <String, List<String>>{
  'ping Complete': [
    'Run Ping',
    'icon:check_circle',
    'Ping example.com',
    'Avg',
    '12ms',
    'Min',
    '10ms',
    'Max',
    '15ms',
    'Success: ',
    '2/3',
    '(67%)',
  ],
  'ping Error_CannotResolveHostName': [
    'Run Ping',
    'icon:error',
    'Ping example.com',
    'The router could not resolve this host name.',
    'Avg',
    '12ms',
    'Min',
    '10ms',
    'Max',
    '15ms',
    'Success: ',
    '2/3',
    '(67%)',
  ],
  'ping Error_Internal': [
    'Run Ping',
    'icon:error',
    'Ping example.com',
    'The router could not complete the ping.',
    'Avg',
    '12ms',
    'Min',
    '10ms',
    'Max',
    '15ms',
    'Success: ',
    '2/3',
    '(67%)',
  ],
  'ping Error_Other': [
    'Run Ping',
    'icon:error',
    'Ping example.com',
    'The router could not complete the ping.',
    'Avg',
    '12ms',
    'Min',
    '10ms',
    'Max',
    '15ms',
    'Success: ',
    '2/3',
    '(67%)',
  ],
  'ping complete': [
    'Run Ping',
    'icon:error',
    'Ping example.com',
    'The router could not complete the ping.',
    'Avg',
    '12ms',
    'Min',
    '10ms',
    'Max',
    '15ms',
    'Success: ',
    '2/3',
    '(67%)',
  ],
  'ping ': [
    'Run Ping',
    'icon:error',
    'Ping example.com',
    'The router could not complete the ping.',
    'Avg',
    '12ms',
    'Min',
    '10ms',
    'Max',
    '15ms',
    'Success: ',
    '2/3',
    '(67%)',
  ],
  'traceroute Complete': [
    'Run Traceroute',
    'icon:check_circle',
    'Traceroute to 8.8.8.8',
    '1 hops',
    '#',
    'Host',
    'IP',
    'Avg RTT',
    '1',
    'router.lan',
    '192.168.1.1',
    '2ms',
  ],
  'traceroute Error_CannotResolveHostName': [
    'Run Traceroute',
    'icon:error',
    'Traceroute to 8.8.8.8',
    '1 hops',
    '#',
    'Host',
    'IP',
    'Avg RTT',
    '1',
    'router.lan',
    '192.168.1.1',
    '2ms',
  ],
  'traceroute Error_MaxHopCountExceeded': [
    'Run Traceroute',
    'icon:error',
    'Traceroute to 8.8.8.8',
    '1 hops',
    '#',
    'Host',
    'IP',
    'Avg RTT',
    '1',
    'router.lan',
    '192.168.1.1',
    '2ms',
  ],
  'traceroute Error_Internal': [
    'Run Traceroute',
    'icon:error',
    'Traceroute to 8.8.8.8',
    '1 hops',
    '#',
    'Host',
    'IP',
    'Avg RTT',
    '1',
    'router.lan',
    '192.168.1.1',
    '2ms',
  ],
  'traceroute Error_Other': [
    'Run Traceroute',
    'icon:error',
    'Traceroute to 8.8.8.8',
    '1 hops',
    '#',
    'Host',
    'IP',
    'Avg RTT',
    '1',
    'router.lan',
    '192.168.1.1',
    '2ms',
  ],
  'traceroute complete': [
    'Run Traceroute',
    'icon:error',
    'Traceroute to 8.8.8.8',
    '1 hops',
    '#',
    'Host',
    'IP',
    'Avg RTT',
    '1',
    'router.lan',
    '192.168.1.1',
    '2ms',
  ],
  'traceroute ': [
    'Run Traceroute',
    'icon:error',
    'Traceroute to 8.8.8.8',
    '1 hops',
    '#',
    'Host',
    'IP',
    'Avg RTT',
    '1',
    'router.lan',
    '192.168.1.1',
    '2ms',
  ],
  'nslookup Complete Success': [
    'Run NS Lookup',
    'icon:check_circle',
    'NS Lookup www.google.com',
    'Complete',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup Success Success': [
    'Run NS Lookup',
    'icon:check_circle',
    'NS Lookup www.google.com',
    'Success',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup Error_DNSServerNotResolved Success': [
    'Run NS Lookup',
    'icon:error',
    'NS Lookup www.google.com',
    'Error_DNSServerNotResolved',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup Error_Internal Success': [
    'Run NS Lookup',
    'icon:error',
    'NS Lookup www.google.com',
    'Error_Internal',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup Error_Other Success': [
    'Run NS Lookup',
    'icon:error',
    'NS Lookup www.google.com',
    'Error_Other',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup complete Success': [
    'Run NS Lookup',
    'icon:error',
    'NS Lookup www.google.com',
    'complete',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup  Success': [
    'Run NS Lookup',
    'icon:error',
    'NS Lookup www.google.com',
    '',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup Complete Error_HostNameNotResolved': [
    'Run NS Lookup',
    'icon:check_circle',
    'NS Lookup www.google.com',
    'Complete',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup Complete Error_Timeout': [
    'Run NS Lookup',
    'icon:check_circle',
    'NS Lookup www.google.com',
    'Complete',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup Complete Error_DNSServerNotAvailable': [
    'Run NS Lookup',
    'icon:check_circle',
    'NS Lookup www.google.com',
    'Complete',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup Complete Error_Other': [
    'Run NS Lookup',
    'icon:check_circle',
    'NS Lookup www.google.com',
    'Complete',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup Complete success': [
    'Run NS Lookup',
    'icon:check_circle',
    'NS Lookup www.google.com',
    'Complete',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
  'nslookup Complete ': [
    'Run NS Lookup',
    'icon:check_circle',
    'NS Lookup www.google.com',
    'Complete',
    '#',
    'IPs',
    'DNS Server',
    'RT',
    '1',
    '142.250.72.4',
    '192.168.1.1',
    '23ms',
  ],
};
