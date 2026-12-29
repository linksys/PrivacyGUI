// #2170 — the router's side of the diagnostics characterization tests.
//
// The seam is `SseOperationAwaiter`: the last layer that holds an Operate's
// answer as data (`OperateResult`) or its timeout as a `TimeoutError`, and the
// layer below everything #2170 moves. The executor, the services, the
// notifiers and the views above it all run for real.
//
// The tests that use this never name `OperateResult`'s page-side readings
// (`PingResult`, `TracerouteResult`, `NsLookupResult`): those move out of the
// USP layer in #2170, and a characterization test has to pass unchanged.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/services/sse_operation_awaiter.dart';

class _MockAwaiter extends Mock implements SseOperationAwaiter {}

/// What the router does with one Operate.
sealed class OperateAnswer {
  const OperateAnswer();
}

/// It ran, and answered with [outputArgs].
final class Ran extends OperateAnswer {
  final Map<String, String> outputArgs;
  const Ran(this.outputArgs);
}

/// It refused the command (`cmd_failure`).
final class Refused extends OperateAnswer {
  final String? code;
  final String? message;
  const Refused({this.code, this.message});
}

/// No OperationComplete arrived in time.
final class TimedOut extends OperateAnswer {
  const TimedOut();
}

/// The answer is held until [release] is called.
final class Held extends OperateAnswer {
  final Completer<OperateAnswer> _gate = Completer();
  Held();
  void release(OperateAnswer answer) => _gate.complete(answer);
}

/// A router that answers diagnostic Operates the way `SseOperationAwaiter`
/// hands them back, and records every call made to it.
class DiagnosticsRouter {
  final SseOperationAwaiter awaiter = _MockAwaiter();

  /// `start`, `end`, and one line per Operate:
  /// `IPPing() Host=1.1.1.1 NumberOfRepetitions=3 timeout=20s`.
  final List<String> calls = [];

  /// Picks the answer for one Operate. Commands are their short names
  /// (`IPPing()`, `TraceRoute()`, `NSLookupDiagnostics()`).
  OperateAnswer Function(String command, Map<String, String> args) answer =
      (command, args) => const Ran({});

  DiagnosticsRouter() {
    registerFallbackValue(Duration.zero);
    registerFallbackValue(const <String, String>{});
    when(() => awaiter.hasSharedSubscription).thenReturn(false);
    when(() => awaiter.startSharedSession(
          referencePath: any(named: 'referencePath'),
          referencePaths: any(named: 'referencePaths'),
        )).thenAnswer((inv) async {
      final paths = inv.namedArguments[#referencePaths] as List<String>?;
      calls.add('start ${paths?.join(' ')}');
    });
    when(() => awaiter.endSharedSession()).thenAnswer((_) async {
      calls.add('end');
    });
    when(() => awaiter.executeInSession(
          operateCommand: any(named: 'operateCommand'),
          args: any(named: 'args'),
          timeout: any(named: 'timeout'),
        )).thenAnswer((inv) => _operate(inv, inSession: true));
    when(() => awaiter.execute(
          operateCommand: any(named: 'operateCommand'),
          referencePath: any(named: 'referencePath'),
          args: any(named: 'args'),
          timeout: any(named: 'timeout'),
        )).thenAnswer((inv) => _operate(inv, inSession: false));
  }

  Future<OperateResult> _operate(Invocation inv,
      {required bool inSession}) async {
    final full = inv.namedArguments[#operateCommand] as String;
    final args = (inv.namedArguments[#args] as Map<String, String>?) ?? {};
    final timeout = inv.namedArguments[#timeout] as Duration? ??
        const Duration(seconds: 60);
    final command = full.split('.').last;
    calls.add([
      command,
      for (final e in args.entries) '${e.key}=${e.value}',
      'timeout=${timeout.inSeconds}s',
      if (!inSession) '(own subscription)',
    ].join(' '));
    var reply = answer(command, args);
    if (reply is Held) reply = await reply._gate.future;
    return switch (reply) {
      Ran(:final outputArgs) => OperateResult(
          commandName: full,
          commandKey: 'key-${calls.length}',
          status: outputArgs['Status'] ?? 'Complete',
          outputArgs: outputArgs,
        ),
      Refused(:final code, :final message) => OperateResult(
          commandName: full,
          commandKey: 'key-${calls.length}',
          status: 'Error',
          outputArgs: const {},
          errorCode: code,
          errorMessage: message,
          refused: true,
        ),
      // What `SseOperationAwaiter` throws when the wait runs out.
      TimedOut() => throw TimeoutError(
          detail: 'OperationComplete not received within '
              '${timeout.inSeconds}s for $full',
        ),
      Held() => throw StateError('a held answer released with another hold'),
    };
  }
}

/// An `IPPing()` answer: [count] echoes, [lost] of them lost, [avg] ms.
Ran pingAnswer({int count = 3, int lost = 0, int avg = 12}) => Ran({
      'Status': 'Complete',
      'SuccessCount': '${count - lost}',
      'FailureCount': '$lost',
      'AverageResponseTime': '$avg',
      'MinimumResponseTime': '${avg - 2}',
      'MaximumResponseTime': '${avg + 3}',
    });

/// Prints [lines] for `/tmp/rowid/pin_list_to_expect.py` to turn into an
/// exact expectation. Capture only: a committed test never calls it.
void pinList(String key, List<String> lines) {
  // ignore: avoid_print
  print('PINL>>${jsonEncode({'key': key, 'lines': lines})}<<PINL');
}

/// The icons the diagnostics views draw, by name.
final _iconNames = <IconData, String>{
  Icons.arrow_downward: 'arrow_downward',
  Icons.arrow_upward: 'arrow_upward',
  Icons.block: 'block',
  Icons.check: 'check',
  Icons.check_circle: 'check_circle',
  Icons.check_circle_outline: 'check_circle_outline',
  Icons.chevron_right: 'chevron_right',
  Icons.circle: 'circle',
  Icons.circle_outlined: 'circle_outlined',
  Icons.close: 'close',
  Icons.devices: 'devices',
  Icons.dns: 'dns',
  Icons.download: 'download',
  Icons.error: 'error',
  Icons.error_outline: 'error_outline',
  Icons.hub: 'hub',
  Icons.info_outline: 'info_outline',
  Icons.language: 'language',
  Icons.lightbulb_outline: 'lightbulb_outline',
  Icons.network_check: 'network_check',
  Icons.network_ping: 'network_ping',
  Icons.remove_circle_outline: 'remove_circle_outline',
  Icons.rocket_launch: 'rocket_launch',
  Icons.route: 'route',
  Icons.search: 'search',
  Icons.skip_next: 'skip_next',
  Icons.speed: 'speed',
  Icons.sync_problem: 'sync_problem',
  Icons.terminal: 'terminal',
  Icons.timer_outlined: 'timer_outlined',
  Icons.upload: 'upload',
  Icons.warning: 'warning',
  Icons.warning_amber_outlined: 'warning_amber_outlined',
  Icons.warning_amber_rounded: 'warning_amber_rounded',
  Icons.wifi: 'wifi',
};

/// What [scope] shows, in layout order: each text, and each icon as
/// `icon:<name>` (an icon is a glyph in a text of its own, so it would read
/// as noise otherwise).
List<String> screenOf(WidgetTester tester, Finder scope) {
  final out = <String>[];
  void visit(Element e) {
    final w = e.widget;
    if (w is Icon) {
      out.add(
          'icon:${_iconNames[w.icon] ?? w.icon?.codePoint.toRadixString(16)}');
      return;
    }
    if (w is RichText) {
      out.add(w.text.toPlainText());
      return;
    }
    e.visitChildElements(visit);
  }

  for (final e in scope.evaluate()) {
    visit(e);
  }
  return out;
}
