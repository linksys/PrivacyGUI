// #2169 — characterization of what a stored notification's body shows, from
// the bridge's JSON to the screen.
//
// THE DECISION GUARDED. The service, not the page, is to decide what a
// notification carries (#2169: no `outputArgs` above `services/`). The rows a
// support engineer reads must not change while that moves: each field in the
// order the device sent it, a refusal showing its error rather than its
// results, and the row's one-line summary saying Success or Failed by whether
// a failure was stored at all.
//
// WHY THIS TEST TYPE. The real service parses a mocked bridge's JSON, and the
// real page renders it. Every text in the open dialog is compared, in order, so
// a row that moves, disappears or is relabelled fails here.
//
// Not tagged `ui`: the two CI jobs exclude `golden||loc||ui`.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/services/usp_bridge_client.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/notification_history/providers/usp_notification_history_notifier.dart';
import 'package:privacy_gui/page/notification_history/services/usp_notification_history_service.dart';
import 'package:privacy_gui/page/notification_history/views/usp_notification_history_view.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/provider_overrides/mock_common.dart';

class _MockBridge extends Mock implements UspBridgeClient {}

const _ms = 1757000000000;

void main() {
  late AppLocalizations loc;
  late _MockBridge bridge;

  setUpAll(() async {
    loc = await AppLocalizations.delegate.load(const Locale('en'));
  });

  setUp(() {
    bridge = _MockBridge();
    when(() => bridge.uspState()).thenAnswer((_) async => const {});
  });

  /// One stored notification, as the history list and its detail read serve it.
  void serve(String msgId, Map<String, dynamic> body, {String? commandKey}) {
    final envelope = {
      'msgId': msgId,
      'originTs': _ms,
      'notificationType': 'OperationComplete',
      if (commandKey != null) 'commandKey': commandKey,
    };
    when(() => bridge.notificationsHistory()).thenAnswer((_) async => {
          'entries': [envelope],
        });
    when(() => bridge.notification(msgId))
        .thenAnswer((_) async => {...envelope, 'body': body});
  }

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        LinksysRoute(
          path: '/',
          name: 'test_root',
          builder: (context, state) => const UspNotificationHistoryView(),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...commonOverrides(),
        notificationHistoryAvailableProvider.overrideWithValue(true),
        uspNotificationHistoryServiceProvider
            .overrideWithValue(UspNotificationHistoryService(bridge)),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeJsonConfig.defaultConfig().createLightTheme(),
        routerConfig: router,
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// Every text in [scope], in the order the page lays it out.
  List<String> textsIn(WidgetTester tester, Finder scope) => tester
      .widgetList<RichText>(
          find.descendant(of: scope, matching: find.byType(RichText)))
      .map((t) => t.text.toPlainText())
      .toList();

  /// The open dialog's texts, between its title and its Close button.
  Future<List<String>> opened(WidgetTester tester) async {
    await tester.tap(find.text('OperationComplete'));
    await tester.pumpAndSettle();
    return textsIn(tester, find.byType(AppDialog));
  }

  /// What the list row says under its type, without opening it.
  List<String> summaryOf(WidgetTester tester, String commandName) => textsIn(
      tester,
      find
          .ancestor(of: find.text(commandName), matching: find.byType(Wrap))
          .first);

  testWidgets(
      'a command that ran lists each result the device sent, in its order',
      (tester) async {
    serve(
      'm1',
      {
        'oper_complete': {
          'command_name': 'Device.IP.Diagnostics.IPPing()',
          'command_key': 'key-abc',
          'output_args': {
            'Status': 'Complete',
            'SuccessCount': '5',
            'AverageResponseTime': '12',
          },
        },
      },
      commandKey: 'key-abc',
    );
    await pump(tester);

    expect(summaryOf(tester, 'Device.IP.Diagnostics.IPPing()'),
        ['Device.IP.Diagnostics.IPPing()', loc.success]);
    expect(await opened(tester), [
      'OperationComplete',
      loc.notificationHistoryMessageId,
      'm1',
      loc.notificationHistoryCommandKey,
      'key-abc',
      'command_name',
      'Device.IP.Diagnostics.IPPing()',
      'command_key',
      'key-abc',
      'Status',
      'Complete',
      'SuccessCount',
      '5',
      'AverageResponseTime',
      '12',
      loc.close,
    ]);
  });

  testWidgets('a result that is not a string reads as its text',
      (tester) async {
    serve('m2', {
      'oper_complete': {
        'command_name': 'X()',
        'command_key': 'k',
        'output_args': {'Count': 3, 'Ok': true},
      },
    });
    await pump(tester);

    final texts = await opened(tester);
    expect(texts.sublist(texts.indexOf('command_key')),
        ['command_key', 'k', 'Count', '3', 'Ok', 'true', loc.close]);
  });

  testWidgets('a refused command shows its error, never its results',
      (tester) async {
    serve('m3', {
      'oper_complete': {
        'command_name': 'Device.IP.Diagnostics.IPPing()',
        'command_key': 'k',
        'output_args': {'Status': 'Complete'},
        'cmd_failure': {'err_code': '7004', 'err_msg': 'Invalid arguments'},
      },
    });
    await pump(tester);

    expect(summaryOf(tester, 'Device.IP.Diagnostics.IPPing()'),
        ['Device.IP.Diagnostics.IPPing()', loc.failed]);
    final texts = await opened(tester);
    expect(texts.sublist(texts.indexOf('command_name')), [
      'command_name',
      'Device.IP.Diagnostics.IPPing()',
      'command_key',
      'k',
      'err_code',
      '7004',
      'err_msg',
      'Invalid arguments',
      loc.close,
    ]);
  });

  testWidgets(
      'a refusal spelled camelCase, or with no code, is a refusal all the same',
      (tester) async {
    serve('m4', {
      'oper_complete': {
        'command_name': 'X()',
        'command_key': 'k',
        'cmd_failure': {'errMsg': 'not permitted'},
      },
    });
    await pump(tester);

    expect(summaryOf(tester, 'X()'), ['X()', loc.failed]);
    final texts = await opened(tester);
    expect(texts.sublist(texts.indexOf('command_key')), [
      'command_key',
      'k',
      'err_code',
      '—',
      'err_msg',
      'not permitted',
      loc.close
    ]);
  });

  testWidgets('a command with neither member ran, and lists no results',
      (tester) async {
    serve('m5', {
      'oper_complete': {'command_name': 'X()', 'command_key': 'k'},
    });
    await pump(tester);

    expect(summaryOf(tester, 'X()'), ['X()', loc.success]);
    final texts = await opened(tester);
    expect(texts.sublist(texts.indexOf('command_key')),
        ['command_key', 'k', loc.close]);
  });
}
