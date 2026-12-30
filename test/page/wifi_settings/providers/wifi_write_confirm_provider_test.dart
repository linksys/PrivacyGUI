import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_write_confirm_provider.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_settings_service.dart';

/// The provider-side half of #1499 / #1460: a WiFi write whose answer never
/// arrives is read back from the router before it is called a failure.
///
/// Driven through the REAL [MutationGate] with a short answer window, so the
/// lock's own timeout — the exact thing #1460 tripped at 30 s, a `TimeoutError`
/// since #1831 — is what the tests exercise. A stand-in lock would hide it.
/// [WifiWriteConfirm] as these tests drive it: the read-back is handed in as
/// [isApplied], over the plan's proof, as it was before the plan carried its
/// own (#2191).
typedef ConfirmWithReadBack = Future<WifiConfirmResult> Function(
  WifiWritePlan plan, {
  required Future<bool> Function(Map<String, dynamic> written) isApplied,
  bool allowRouterAway,
  Duration? readBackAfter,
});

/// [confirm] with each plan's read-back answered by the test's `isApplied`.
ConfirmWithReadBack withReadBack(WifiWriteConfirm confirm) =>
    (p, {required isApplied, allowRouterAway = false, readBackAfter}) =>
        confirm(
          WifiWritePlan(
            params: p.params,
            proof: p.proof,
            count: p.count,
            send: p.send,
            hasLanded: () => isApplied(p.proof),
          ),
          allowRouterAway: allowRouterAway,
          readBackAfter: readBackAfter,
        );

void main() {
  const params = {'Device.WiFi.SSID.1.SSID': 'NewHome'};
  WifiWritePlan plan(Future<WifiWriteOutcome> Function() send,
          {Map<String, dynamic> p = params,
          Map<String, dynamic>? proof,
          int count = 1}) =>
      WifiWritePlan(
        params: p,
        proof: proof ?? p,
        send: send,
        count: count,
        // Every confirm here goes through [withReadBack], which supplies it.
        hasLanded: () async => throw StateError('read back via withReadBack'),
      );

  late ProviderContainer container;
  setUp(() {
    container = ProviderContainer(overrides: [
      mutationGateProvider.overrideWithValue(MutationGate()),
      wifiAnswerWindowProvider
          .overrideWithValue(const Duration(milliseconds: 50)),
      wifiReadBackIntervalProvider
          .overrideWithValue(const Duration(milliseconds: 10)),
      wifiSaveDeadlineProvider
          .overrideWithValue(const Duration(milliseconds: 200)),
    ]);
  });
  tearDown(() => container.dispose());

  /// Runs the default (no allowRouterAway) path, which only ever confirms or
  /// throws — so it unwraps the count and fails on anything else.
  Future<int> run(
    WifiWritePlan p, {
    required Future<bool> Function(Map<String, dynamic>) isApplied,
  }) async {
    final result = await withReadBack(container.read(wifiWriteConfirmProvider))(
        p,
        isApplied: isApplied);
    return switch (result) {
      WifiConfirmed(:final count) => count,
      WifiRouterAway() =>
        throw StateError('routerAway without allowRouterAway'),
    };
  }

  test('a confirmed write returns its count and never reads back', () async {
    var reads = 0;
    final count = await run(
      plan(() async => WifiWriteOutcome.confirmed, count: 2),
      isApplied: (_) async {
        reads++;
        return true;
      },
    );

    expect(count, 2);
    expect(reads, 0);
  });

  test('an unanswered write that reads back is confirmed', () async {
    final seen = <Map<String, dynamic>>[];
    await run(
      plan(() async => WifiWriteOutcome.unanswered),
      isApplied: (w) async {
        seen.add(w);
        return true;
      },
    );

    expect(seen.single, params, reason: 'reads back exactly what it planned');
  });

  test(
      'outlasting the lock window is read back WITH the planned params '
      '(#1460: the SET took 35.4 s, the lock gave up at 30, the setting had '
      'applied)', () async {
    final seen = <Map<String, dynamic>>[];
    await run(
      // Never answers inside the 50 ms window.
      plan(() => Completer<WifiWriteOutcome>().future),
      isApplied: (w) async {
        seen.add(w);
        return true;
      },
    );

    // The reply never came, so the params can only have come from the plan.
    // Reading back an empty map here would "confirm" without checking anything.
    expect(seen.single, params);
  });

  test('keeps reading while the router is not on the new values yet', () async {
    var reads = 0;
    await run(
      plan(() async => WifiWriteOutcome.unanswered),
      isApplied: (_) async => ++reads >= 3,
    );

    expect(reads, 3);
  });

  test('a failed read is "not yet", not an error', () async {
    var reads = 0;
    await run(
      plan(() async => WifiWriteOutcome.unanswered),
      isApplied: (_) async {
        if (++reads == 1) throw const NetworkError(detail: 'radios settling');
        return true;
      },
    );

    expect(reads, 2);
  });

  test(
      'never reading back by the deadline is a ServiceError — no false '
      'success', () async {
    await expectLater(
      run(
        plan(() async => WifiWriteOutcome.unanswered),
        isApplied: (_) async => false,
      ),
      throwsA(isA<ServiceError>()),
    );
  });

  test('a refusal from the write propagates unchanged', () async {
    await expectLater(
      run(
        plan(() async => throw const InvalidInputError(detail: 'rejected')),
        isApplied: (_) async => true,
      ),
      throwsA(isA<InvalidInputError>()),
    );
  });

  test(
      'an unanswered write with NO proof is a failure, never a success — a '
      'password-only change cannot be read back (CLOUD_GUARDIANS#215)',
      () async {
    var reads = 0;
    await expectLater(
      run(
        plan(
          () async => WifiWriteOutcome.unanswered,
          p: const {
            'Device.WiFi.AccessPoint.1.Security.ModeEnabled': 'WPA2-Personal',
            'Device.WiFi.AccessPoint.1.Security.KeyPassphrase': 'x',
          },
          proof: const {},
        ),
        isApplied: (_) async {
          reads++;
          return true;
        },
      ),
      throwsA(isA<ServiceError>()),
    );
    expect(reads, 0, reason: 'nothing to read back, so nothing is read');
  });

  test('reads back the proof, not the params', () async {
    final seen = <Map<String, dynamic>>[];
    await run(
      plan(
        () async => WifiWriteOutcome.unanswered,
        p: const {
          'Device.WiFi.SSID.1.SSID': 'NewHome',
          'Device.WiFi.SSID.1.Enable': true,
        },
        proof: const {'Device.WiFi.SSID.1.SSID': 'NewHome'},
      ),
      isApplied: (w) async {
        seen.add(w);
        return true;
      },
    );

    expect(seen.single, {'Device.WiFi.SSID.1.SSID': 'NewHome'});
  });

  group('the real default timings — no overrides', () {
    // The other tests shrink the timings so they run fast. These run the
    // shipped 30 s / 3 s / 60 s, through fakeAsync, because a defect in a
    // default is invisible to a test that replaces it. That only works because
    // the provider times itself with `clock` — fakeAsync does not move
    // `Stopwatch()`.
    late ProviderContainer real;
    setUp(() => real = ProviderContainer(overrides: [
          mutationGateProvider.overrideWithValue(MutationGate()),
        ]));
    tearDown(() => real.dispose());

    test(
        '#1460 exactly: the SET answers at 35.4 s — past the 30 s window — '
        'and the read-back confirms it', () {
      fakeAsync((async) {
        Object? error;
        var confirmed = false;
        var reads = 0;
        withReadBack(real.read(wifiWriteConfirmProvider))(
          plan(() async {
            await Future<void>.delayed(const Duration(milliseconds: 35400));
            return WifiWriteOutcome.confirmed;
          }),
          // Applied from the start; the app just never heard so in time.
          isApplied: (_) async {
            reads++;
            return true;
          },
        ).then((_) {
          confirmed = true;
        }, onError: (Object e) {
          error = e;
        });

        async.elapse(const Duration(seconds: 29));
        expect(confirmed, isFalse, reason: 'still inside the 30 s window');
        async.elapse(const Duration(seconds: 2));
        expect(error, isNull, reason: 'past 30 s is a read-back, not an error');
        expect(confirmed, isTrue);
        expect(reads, 1);
      });
    });

    test('gives up at the 60 s deadline, not before', () {
      fakeAsync((async) {
        Object? error;
        withReadBack(real.read(wifiWriteConfirmProvider))(
          plan(() async => WifiWriteOutcome.unanswered),
          isApplied: (_) async => false,
        ).then((_) {}, onError: (Object e) {
          error = e;
        });

        async.elapse(const Duration(seconds: 57));
        expect(error, isNull, reason: 'still polling every 3 s');
        async.elapse(const Duration(seconds: 4));
        expect(error, isA<ServiceError>());
      });
    });
  });

  group('the SET still in flight at the deadline (bench round 2)', () {
    // Bench, 2026-10-07 (M60, 2.0.2, local), Quick Setup rename + password:
    // sent 11:54:02; every read-back from 30 s on REACHED the router and read
    // the old name; the save failed at 60 s; the SET itself returned at
    // 11:55:02 — 60.04 s. Round 1 the same SET returned at 60.0 s. FW 2.0.2
    // changes the values when the reload ends and answers the SET then, so a
    // 60 s deadline from the write is one step short every time.
    late ProviderContainer real;
    setUp(() => real = ProviderContainer(overrides: [
          mutationGateProvider.overrideWithValue(MutationGate()),
        ]));
    tearDown(() => real.dispose());

    test(
        'old values until the SET returns at 60.04 s, new after — confirmed, '
        'not failed', () {
      fakeAsync((async) {
        Object? error;
        WifiConfirmResult? result;
        var applied = false;
        withReadBack(real.read(wifiWriteConfirmProvider))(
          plan(() async {
            await Future<void>.delayed(const Duration(milliseconds: 60040));
            applied = true; // the reload ends, the values change, it answers
            return WifiWriteOutcome.unanswered;
          }),
          isApplied: (_) async => applied,
          allowRouterAway: true,
        ).then((r) {
          result = r;
        }, onError: (Object e) {
          error = e;
        });

        async.elapse(const Duration(seconds: 61));
        expect(error, isNull,
            reason: 'reading the old value while the SET is in flight is '
                '"not yet", not a refusal');
        async.elapse(const Duration(seconds: 5));
        expect(error, isNull);
        expect(result, isA<WifiConfirmed>());
      });
    });

    test('a SET that finally answers with success is confirmed at once', () {
      fakeAsync((async) {
        WifiConfirmResult? result;
        var reads = 0;
        withReadBack(real.read(wifiWriteConfirmProvider))(
          plan(() async {
            await Future<void>.delayed(const Duration(seconds: 70));
            return WifiWriteOutcome.confirmed;
          }),
          isApplied: (_) async {
            reads++;
            return false;
          },
        ).then((r) {
          result = r;
        });

        // Noticed on the next read-back cycle — within one 3 s interval.
        async.elapse(const Duration(seconds: 73));
        expect(result, isA<WifiConfirmed>());
        final readsAtAnswer = reads;
        async.elapse(const Duration(seconds: 10));
        expect(reads, readsAtAnswer, reason: 'nothing left to read back');
      });
    });

    test(
        'SET returned, router reachable, still the old values after the grace '
        'period ⇒ a failure', () {
      fakeAsync((async) {
        Object? error;
        withReadBack(real.read(wifiWriteConfirmProvider))(
          plan(() async {
            await Future<void>.delayed(const Duration(seconds: 40));
            return WifiWriteOutcome.unanswered;
          }),
          isApplied: (_) async => false,
          allowRouterAway: true,
        ).then((_) {}, onError: (Object e) {
          error = e;
        });

        async.elapse(const Duration(seconds: 59));
        expect(error, isNull, reason: 'still inside the deadline');
        async.elapse(const Duration(seconds: 5));
        expect(error, isA<ServiceError>(),
            reason: 'the router answered and has said no for long enough');
      });
    });

    test(
        'a SET that ends just before the deadline still gets a read-back '
        'after it, even when the read right at the answer is stale', () {
      fakeAsync((async) {
        Object? error;
        WifiConfirmResult? result;
        Duration? endedAt;
        final sinceStart = clock.stopwatch()..start();
        withReadBack(real.read(wifiWriteConfirmProvider))(
          plan(() async {
            await Future<void>.delayed(const Duration(milliseconds: 58900));
            endedAt = sinceStart.elapsed;
            return WifiWriteOutcome.unanswered;
          }),
          // The router reads the new values only a beat after it answers —
          // so the first read after the answer can still be stale.
          isApplied: (_) async {
            final end = endedAt;
            return end != null &&
                sinceStart.elapsed > end + const Duration(milliseconds: 1500);
          },
        ).then((r) {
          result = r;
        }, onError: (Object e) {
          error = e;
        });

        async.elapse(const Duration(seconds: 70));
        expect(error, isNull,
            reason: 'a ruling waits one read-back interval past the answer');
        expect(result, isA<WifiConfirmed>());
      });
    });

    test('a SET that never returns is ruled at the hard limit, not forever',
        () {
      fakeAsync((async) {
        Object? error;
        withReadBack(real.read(wifiWriteConfirmProvider))(
          plan(() => Completer<WifiWriteOutcome>().future),
          isApplied: (_) async => false,
        ).then((_) {}, onError: (Object e) {
          error = e;
        });

        async.elapse(const Duration(seconds: 100));
        expect(error, isNull, reason: 'the SET is still in flight');
        async.elapse(const Duration(seconds: 25));
        expect(error, isA<ServiceError>());
      });
    });
  });

  group('router away at the deadline', () {
    // Bench, 2026-10-07 (M60, 2.0.2): a Quick Setup rename. The one SET went
    // out; every read-back for 60 s failed because the browser was rejoining
    // the renamed network; at 60 s the save reported failure — though the
    // router had applied it and the user was back on the new password.
    test(
        'with allowRouterAway, never reaching the router is "routerAway" with '
        'the proof to read later — not a failure', () async {
      final result =
          await withReadBack(container.read(wifiWriteConfirmProvider))(
        plan(() async => WifiWriteOutcome.unanswered),
        isApplied: (_) async =>
            throw const NetworkError(detail: 'Failed to fetch'),
        allowRouterAway: true,
      );

      expect(result, isA<WifiRouterAway>());
      expect((result as WifiRouterAway).plan.proof, params);
    });

    test('without it, never reaching the router is still a failure', () async {
      await expectLater(
        withReadBack(container.read(wifiWriteConfirmProvider))(
          plan(() async => WifiWriteOutcome.unanswered),
          isApplied: (_) async =>
              throw const NetworkError(detail: 'Failed to fetch'),
        ),
        throwsA(isA<ServiceError>()),
      );
    });

    test(
        'reaching the router and reading the wrong values is a failure even '
        'with allowRouterAway — the router answered, and said no', () async {
      await expectLater(
        withReadBack(container.read(wifiWriteConfirmProvider))(
          plan(() async => WifiWriteOutcome.unanswered),
          isApplied: (_) async => false,
          allowRouterAway: true,
        ),
        throwsA(isA<ServiceError>()),
      );
    });
  });

  group('readBackAfter — an answer is not enough (#1692)', () {
    // The WiFi Advanced tab sends its parts in one Set with allowPartial, so a
    // part can be refused on its own; and the MLO setter only schedules its
    // Wi-Fi restart (an MLO Set was answered in 166 ms on the bench,
    // 2026-10-15, FW 2.0.3.26101472). Either way the answer cannot be the end
    // of the save.

    test('an answered write is still read back, and a "no" fails the save',
        () async {
      var reads = 0;
      await expectLater(
        withReadBack(container.read(wifiWriteConfirmProvider))(
          plan(() async => WifiWriteOutcome.confirmed),
          isApplied: (_) async {
            reads++;
            return false;
          },
          readBackAfter: Duration.zero,
        ),
        throwsA(isA<ServiceError>()),
        reason: 'one part refused inside an accepted Set is a failed save',
      );
      expect(reads, greaterThan(0));
    });

    test('an answered write that reads back is confirmed', () async {
      final seen = <Map<String, dynamic>>[];
      final result =
          await withReadBack(container.read(wifiWriteConfirmProvider))(
        plan(() async => WifiWriteOutcome.confirmed, count: 3),
        isApplied: (w) async {
          seen.add(w);
          return true;
        },
        readBackAfter: Duration.zero,
      );

      expect(result, isA<WifiConfirmed>());
      expect((result as WifiConfirmed).count, 3);
      expect(seen.single, params);
    });

    late ProviderContainer real;
    setUp(() => real = ProviderContainer(overrides: [
          mutationGateProvider.overrideWithValue(MutationGate()),
        ]));
    tearDown(() => real.dispose());

    test('nothing is read, and nothing settles, before the floor', () {
      fakeAsync((async) {
        var reads = 0;
        var confirmed = false;
        withReadBack(real.read(wifiWriteConfirmProvider))(
          // Answered at once, the way the MLO Set was.
          plan(() async => WifiWriteOutcome.confirmed),
          isApplied: (_) async {
            reads++;
            return true;
          },
          readBackAfter: const Duration(seconds: 60),
        ).then((_) {
          confirmed = true;
        });

        async.elapse(const Duration(seconds: 59));
        expect((reads, confirmed), (0, false),
            reason: 'the restart is not over yet; a read now proves nothing');
        async.elapse(const Duration(seconds: 2));
        expect((reads, confirmed), (1, true));
      });
    });

    test('the deadline counts from the floor, not from the write', () {
      fakeAsync((async) {
        Object? error;
        var confirmed = false;
        withReadBack(real.read(wifiWriteConfirmProvider))(
          plan(() async => WifiWriteOutcome.confirmed),
          // The router still away for 40 s past the floor.
          isApplied: (_) async {
            if (clock
                .now()
                .isBefore(_start.add(const Duration(seconds: 100)))) {
              throw const NetworkError(detail: 'Failed to fetch');
            }
            return true;
          },
          readBackAfter: const Duration(seconds: 60),
        ).then((_) {
          confirmed = true;
        }, onError: (Object e) {
          error = e;
        });

        async.elapse(const Duration(seconds: 105));
        expect(error, isNull,
            reason: 'a 60 s deadline from the write would leave one read');
        expect(confirmed, isTrue);
      }, initialTime: _start);
    });

    test('a refusal still propagates unchanged', () async {
      await expectLater(
        withReadBack(container.read(wifiWriteConfirmProvider))(
          plan(() async => throw const InvalidInputError(detail: 'rejected')),
          isApplied: (_) async => true,
          readBackAfter: Duration.zero,
        ),
        throwsA(isA<InvalidInputError>()),
      );
    });
  });

  test('nothing to write sends nothing and reads nothing', () async {
    var sends = 0;
    var reads = 0;
    final count = await run(
      plan(() async {
        sends++;
        return WifiWriteOutcome.confirmed;
      }, p: const {}, count: 0),
      isApplied: (_) async {
        reads++;
        return true;
      },
    );

    expect((count, sends, reads), (0, 0, 0));
  });
}

final _start = DateTime(2026, 10, 15, 12);
