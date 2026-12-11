/// #1551 (W5) — the router installs, and the app watches it do so.
///
/// The shape mirrors `firmware_router_ota_check_service_test.dart` because the
/// dispatch is literally the same `Download` with `AutoActivate` flipped. What is
/// new is everything after the dispatch, and it is new for one reason: this flow
/// has **no completion signal**. The router reboots in the middle of it, so the
/// end of a successful install looks exactly like the network going away.
///
/// So the fed sequences below are the specification. Each one is a list of
/// `(fwup_state, fwup_progress)` readings — the two parameters the router
/// publishes — and each asserts either what the caller is told, or what a progress
/// bar is allowed to render, or both. Three of them exist because they were
/// measured on the bench; the ones after `state=3` are the ticket's design
/// assumption, and are marked as such where they appear.
///
/// **Timing is injected, never waited on.** Every service here gets millisecond
/// intervals. The cadence test at the bottom asserts only that the two intervals
/// are different, not what they are — the numbers themselves are pinned as
/// constants, because an assertion that a 1-second gap is 1 second is an assertion
/// about the machine the suite runs on.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/core/usp/services/sse_operation_awaiter.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_ota_install_progress.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_install_result.dart';
import 'package:privacy_gui/page/firmware_update/services/firmware_install_service.dart';
import 'package:privacy_gui/page/firmware_update/services/usp_firmware_update_service.dart';

import '../../../mocks/short_window_lock.dart';
import '../../../mocks/test_data/firmware_update_test_data.dart';

class MockUspFirmwareUpdateService extends Mock
    implements UspFirmwareUpdateService {}

class MockSseOperationAwaiter extends Mock implements SseOperationAwaiter {}

/// One `(fwup_state, fwup_progress)` pair, through the real mapping site.
FirmwareAutoUpdateUIModel _at(String state, [int progress = 0]) =>
    UspFirmwareUpdateService.mapAutoUpdateStatus(
        FirmwareUpdateTestData.autoUpdate(
      fwupState: state,
      fwupProgress: '$progress',
    ));

void main() {
  late MockUspFirmwareUpdateService firmware;
  late MockSseOperationAwaiter awaiter;
  late UspMutationLock lock;
  late OperationCompleteWatch watch;
  late List<FirmwareOtaInstallProgress> emitted;

  /// A service whose loop turns over fast enough to run inside a test.
  FirmwareInstallService buildService({
    Duration checkingPollInterval = const Duration(milliseconds: 2),
    Duration busyPollInterval = const Duration(milliseconds: 2),
    Duration startupGrace = const Duration(milliseconds: 20),
    Duration ceiling = const Duration(milliseconds: 400),
    Duration localRefusalWindow = const Duration(milliseconds: 40),
    Duration localPollInterval = const Duration(milliseconds: 4),
    bool withAwaiter = true,
  }) =>
      FirmwareInstallService(
        // Two functions, not the object. The install verb is one of them here, so
        // the compiler is not being asked to hide it — what it does hide is
        // everything else on that service, in particular `setAutoUpdatePolicy`:
        // this flow reads `autoupdate_flags` on every poll and must never write it.
        dispatchOtaInstall: firmware.requestOtaInstall,
        dispatchLocalInstall: firmware.triggerLocalDownload,
        readAutoUpdate: firmware.fetchAutoUpdate,
        awaiter: withAwaiter ? awaiter : null,
        lock: lock,
        checkingPollInterval: checkingPollInterval,
        busyPollInterval: busyPollInterval,
        startupGrace: startupGrace,
        ceiling: ceiling,
        localRefusalWindow: localRefusalWindow,
        localPollInterval: localPollInterval,
      );

  /// Feeds [sequence] one reading per poll, holding the last one forever.
  void feed(List<FirmwareAutoUpdateUIModel> sequence) {
    var i = 0;
    when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
      final reading = sequence[i < sequence.length ? i : sequence.length - 1];
      i++;
      return reading;
    });
  }

  /// The pre-dispatch read fails, then [sequence] is fed one reading per poll.
  ///
  /// How a watch with no baseline is reached: the grace then takes its first poll
  /// as the value the router "already had".
  void failPreDispatchReadThen(List<FirmwareAutoUpdateUIModel> sequence) {
    var i = -1;
    when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
      if (i++ < 0) throw NetworkError();
      return sequence[i < sequence.length ? i : sequence.length - 1];
    });
  }

  setUp(() {
    firmware = MockUspFirmwareUpdateService();
    awaiter = MockSseOperationAwaiter();
    lock = UspMutationLock();
    watch = OperationCompleteWatch.detached();
    emitted = [];
    when(() => awaiter.watchOperationComplete(
            referencePath: any(named: 'referencePath')))
        .thenAnswer((_) async => watch);
    when(() =>
            firmware.requestOtaInstall(otaInstance: any(named: 'otaInstance')))
        .thenAnswer((_) async => 'install-key-1');
    when(() => firmware.triggerLocalDownload(
        targetInstance: any(named: 'targetInstance'))).thenAnswer((_) async {});
  });

  group('the dispatch', () {
    test('asks the ota instance, and subscribes before it asks', () async {
      feed([_at('0')]);

      await buildService().installOta(otaInstance: 3);

      // Same ordering as the check, and it matters more: `cmd_failure` arrives
      // ~49ms after the dispatch and is the only channel a refusal appears on.
      // Miss it on an install and a refused flash reads as a flash in progress
      // for the whole ceiling.
      verifyInOrder([
        () => awaiter.watchOperationComplete(
            referencePath: 'Device.DeviceInfo.FirmwareImage.'),
        () => firmware.requestOtaInstall(otaInstance: 3),
      ]);
    });

    test('releases the subscription even when the install throws', () async {
      var released = false;
      watch = OperationCompleteWatch.detached(
          onRelease: () async => released = true);
      when(() => firmware.fetchAutoUpdate()).thenThrow(NetworkError());

      await expectLater(
        buildService().installOta(otaInstance: 3),
        throwsA(isA<ServiceError>()),
      );
      expect(released, isTrue);
    });

    test('releases the subscription on the ordinary path too', () async {
      // The `Device.LocalAgent.Subscription.` half of the acceptance: created on
      // entry, gone on exit. A flash that leaves its subscription behind leaves it
      // behind across a reboot, when nothing is left to release it.
      var released = false;
      watch = OperationCompleteWatch.detached(
          onRelease: () async => released = true);
      feed([_at('0'), _at('3', 10), _at('4', 0)]);

      await buildService().installOta(otaInstance: 3);

      expect(released, isTrue);
    });

    test('a subscription that will not open does not sink the install',
        () async {
      when(() => awaiter.watchOperationComplete(
              referencePath: any(named: 'referencePath')))
          .thenThrow(Exception('subscription POST failed'));
      feed([_at('0'), _at('3', 5)]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
      verify(() => firmware.requestOtaInstall(otaInstance: 3)).called(1);
    });

    test('an SSE that is down is not a failed install', () async {
      // What `watchOperationComplete` returns when the manager is disconnected:
      // a detached watch nobody can feed. It must read as "no refusal channel",
      // never as a refusal — a false failure here would abandon a flash that is
      // actually running.
      watch = OperationCompleteWatch.detached();
      feed([_at('0'), _at('1'), _at('3', 20), _at('4', 0)]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('holds the mutation lock for the operate and not for the poll',
        () async {
      bool? lockedDuringDispatch;
      var lockedDuringPoll = false;
      when(() => firmware.requestOtaInstall(
          otaInstance: any(named: 'otaInstance'))).thenAnswer((_) async {
        lockedDuringDispatch = lock.isLocked;
        return 'install-key-1';
      });
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
        if (lock.isLocked) lockedDuringPoll = true;
        return _at('0');
      });

      await buildService().installOta(otaInstance: 3);

      // The width is the point. This loop can run for twenty minutes; a lock held
      // across it would block every other mutation in the app for that long and
      // would sit under the lock's own 30s timeout.
      expect(lockedDuringDispatch, isTrue);
      expect(lockedDuringPoll, isFalse);
      expect(lock.isLocked, isFalse);
    });

    test('runs without an awaiter at all', () async {
      feed([_at('0'), _at('3', 1)]);

      final result =
          await buildService(withAwaiter: false).installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
      verifyNever(() => awaiter.watchOperationComplete(
          referencePath: any(named: 'referencePath')));
    });

    test('a mutation timeout leaves as a ServiceError, not a TimeoutException',
        () async {
      // While the lock threw a bare `TimeoutException`, every `on ServiceError`
      // between here and the button was blind to it, so the dispatch appeared to
      // do nothing for 30s, left no failure card, and then escaped an unawaited
      // `onTap` as an uncaught async error. The lock raises a `TimeoutError` now
      // (#1831), for its own timeout and for a `TimeoutException` thrown inside
      // it; this pins that the dispatch's reaches the caller as one.
      //
      // Thrown from the dispatcher, inside the real lock: the half where a
      // `TimeoutException` comes out of the action. The lock's own window running
      // out is the next test.
      when(() => firmware.requestOtaInstall(
              otaInstance: any(named: 'otaInstance')))
          .thenThrow(TimeoutException(
              'USP mutation timed out after 30s', const Duration(seconds: 30)));
      feed([_at('0')]);

      await expectLater(
        buildService().installOta(otaInstance: 3),
        throwsA(isA<TimeoutError>()),
      );
      // Exactly one read, and it is the baseline taken *before* the dispatch — not
      // the poll loop, which a failed dispatch must never reach. Counted rather
      // than forbidden because the baseline is the fix for the suppressed
      // `checking` phase, so a `verifyNever` here would forbid the thing this
      // service is now required to do.
      verify(() => firmware.fetchAutoUpdate()).called(1);
    });

    test('the lock giving up on the dispatch leaves as a TimeoutError',
        () async {
      // The other half: the dispatch never answers and the lock's own window
      // runs out. The real lock with its window shortened, so what reaches the
      // caller is what production throws.
      lock = ShortWindowLock();
      when(() => firmware.requestOtaInstall(
              otaInstance: any(named: 'otaInstance')))
          .thenAnswer((_) => Completer<String>().future);
      feed([_at('0')]);

      await expectLater(
        buildService().installOta(otaInstance: 3),
        throwsA(isA<TimeoutError>()),
      );
      // The baseline read only, as above: the poll loop is never reached.
      verify(() => firmware.fetchAutoUpdate()).called(1);
      expect(lock.isLocked, isFalse);
    });

    test('a dispatch with no commandKey never reaches the poll loop', () async {
      when(() => firmware.requestOtaInstall(
              otaInstance: any(named: 'otaInstance')))
          .thenThrow(UspCompleteFailureError(
              summary: 'no commandKey', failures: const []));
      feed([_at('0')]);

      await expectLater(
        buildService().installOta(otaInstance: 3),
        throwsA(isA<ServiceError>()),
      );
      // One read: the pre-dispatch baseline. See the test above.
      verify(() => firmware.fetchAutoUpdate()).called(1);
    });
  });

  // #1996. One read before the dispatch, owned by this module: it is the busy
  // refusal, and the same reading is both baselines. The notifier used to take its
  // own copy first, for the refusal and for `verify()`'s baseline, so an OTA install
  // read the router twice before dispatching.
  group('before the dispatch', () {
    test('a router already updating is refused, and nothing is sent', () async {
      feed([_at('4', 30)]);
      var dispatching = 0;

      final result = await buildService().installOta(
        otaInstance: 3,
        onDispatching: () => dispatching++,
      );

      expect(result.verdict, FirmwareInstallVerdict.alreadyRunning);
      expect(dispatching, 0,
          reason: 'the phase must not move for an install that never starts');
      verifyNever(() =>
          firmware.requestOtaInstall(otaInstance: any(named: 'otaInstance')));
      verifyNever(() => awaiter.watchOperationComplete(
          referencePath: any(named: 'referencePath')));
    });

    test('a checking router is refused too, because mode 2 checks first',
        () async {
      feed([_at('1')]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.alreadyRunning);
    });

    test('a read that fails allows the install, with no baseline', () async {
      // The refusal is about the user's flow, not the router's safety: the firmware
      // serialises `fwupd` itself, so a second dispatch is untidy rather than
      // dangerous. A diagnostic read that hiccuped must not block a real update.
      var reads = 0;
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
        if (reads++ == 0) throw NetworkError();
        return _at('3', 10);
      });

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
      expect(result.codeBeforeDispatch, isNull);
      verify(() => firmware.requestOtaInstall(otaInstance: 3)).called(1);
    });

    test('says when it is about to dispatch, and only then', () async {
      final order = <String>[];
      feed([_at('0'), _at('3', 10)]);
      when(() => firmware.requestOtaInstall(
          otaInstance: any(named: 'otaInstance'))).thenAnswer((_) async {
        order.add('dispatch');
        return 'install-key-1';
      });

      await buildService().installOta(
        otaInstance: 3,
        onDispatching: () => order.add('dispatching'),
      );

      expect(order, ['dispatching', 'dispatch']);
    });

    test('hands back the error code it read before the dispatch', () async {
      // `verify()` compares against it after the reboot, so the baseline the watch
      // used and the one the backstop uses are one reading.
      feed([
        FirmwareUpdateTestData.autoUpdateModel(
            rawState: '0', errorCode: FirmwareUpdateErrorCode.signature),
        _at('3', 10),
      ]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.codeBeforeDispatch, FirmwareUpdateErrorCode.signature);
    });
  });

  group('the fed sequences', () {
    test('(0,100) is idle, and 100 renders nowhere', () async {
      // Measured: `fwup_progress` rests at 100 after `fwupd -m 1` and at 0 after
      // `-m 3`. Both are ordinary idle, so no value of it means "finished" — a
      // bar at 100% here would report a completed install that never ran.
      feed([_at('0', 100)]);

      final result = await buildService()
          .installOta(otaInstance: 3, onProgress: emitted.add);

      expect(result.verdict, FirmwareInstallVerdict.idle);
      expect(emitted.map((p) => p.percent), everyElement(isNull));
    });

    test('(1,57) is checking, and 57 appears nowhere', () async {
      // The check phase drives `fwup_progress` in one measured run and holds it at
      // 0 in another. A spinner is the only honest rendering, so `percent` is null
      // even though a number is present.
      //
      // The leading 0 is the pre-dispatch reading, and every install-path sequence
      // here has one for the same reason the router does: `fwupd` is spawned in the
      // background, so the first read back is whatever the last run left. It is
      // held rather than published — see the leftover-5 test below — so a sequence
      // that opened on the reading it wanted to assert would be asserting about a
      // reading this service is required to ignore.
      feed([_at('0'), _at('1', 57), _at('1', 57), _at('0', 57)]);

      await buildService().installOta(otaInstance: 3, onProgress: emitted.add);

      expect(emitted.first.status, FirmwareAutoUpdateStatus.checking);
      expect(emitted.first.rawProgress, 57);
      expect(emitted.map((p) => p.percent), everyElement(isNull));
    });

    test('1/0 → 1/100 → 3/0 → 3/45 → 4/x never goes backwards from 100%',
        () async {
      // `AutoActivate="true"` is `fwupd -m 2`: check, then download, then flash.
      // So `fwup_progress` runs 0→100 twice for one install, and the check's 100
      // must not be shown at all — otherwise the download's 0 reads as a bar
      // falling off a cliff.
      // The trailing 0 is the reboot arriving as a state change rather than as a
      // dropped connection; it ends the loop so the emitted list is the whole of
      // what a bar would have been asked to draw, not a prefix of it.
      feed([
        _at('0', 0),
        _at('1', 0),
        _at('1', 100),
        _at('3', 0),
        _at('3', 45),
        _at('4', 0),
        _at('0', 100),
      ]);

      final result = await buildService()
          .installOta(otaInstance: 3, onProgress: emitted.add);

      // Position 4 is the flash, and it now carries a number: `fwup_progress` was
      // measured publishing 0 then 50 during `fwup_state=4` on a real install. The
      // check's 100 is still nowhere — that is what this test is named for — and the
      // download's 45 does not carry into the flash, because the phases do not share
      // a scale and the title above the bar changes with them.
      expect(
          emitted.map((p) => p.percent).toList(), [null, null, 0, 45, 0, null]);
      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('1/0 → 1/100 → 0/100 says so, instead of getting stuck installing',
        () async {
      // The boundary `AutoActivate="true"` creates: mode 2 checks first, and its
      // check can disagree with the version we showed. The dispatch was accepted,
      // nothing was downloaded, and the caller has to be able to say that rather
      // than sit on a progress bar until the ceiling.
      //
      // The leading 0 is the pre-dispatch reading (#1995). Without it the 1s are the
      // baseline, held back by the grace as the previous run's, and the check is
      // never seen — which is the other idle, below, and claims nothing.
      feed([_at('0'), _at('1', 0), _at('1', 100), _at('0', 100)]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.noUpdateFound);
    });

    test('a state 0 seen before the router has started is not an answer',
        () async {
      // `fwupd` is spawned in the background, so the first read after a dispatch
      // routinely still says 0. Concluding "nothing to install" there would make
      // every install report failure on a fast poll.
      feed([_at('0'), _at('0'), _at('1'), _at('3', 10)]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('the 5 left behind by the last update is not this one\'s failure',
        () async {
      // The bug the grace was written for and originally missed. `fwup_state` is a
      // persistent sysevent scalar — it is not cleared per run — so a router whose
      // previous update failed sits at 5 until the next one moves it. A grace that
      // only forgave 0 therefore reported `failed` on the *first poll of every
      // install* on such a router, about a second in, while `fwupd` went on to
      // download, flash and reboot underneath a card reading "Update Failed". And
      // it would have done it again on every retry, because nothing about the
      // router changes to break the loop.
      feed([_at('5'), _at('5'), _at('1'), _at('3', 10)]);

      final result = await buildService()
          .installOta(otaInstance: 3, onProgress: emitted.add);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
      // And the stale value is not merely un-concluded-from, it is unpublished:
      // one leftover `rebooting` reading reaching the notifier would put the
      // "restarting, don't unplug it" card on screen before anything had been
      // dispatched, whatever the verdict eventually says.
      expect(emitted.map((p) => p.status),
          isNot(contains(FirmwareAutoUpdateStatus.rebooting)));
    });

    test('the 3 left behind by the last update draws no progress bar',
        () async {
      // The same staleness one layer up. A router interrupted mid-download rests
      // at 3, and publishing that reading would promote the phase to `installing`
      // and draw a download that has not started — with a percentage taken from
      // whatever `fwup_progress` the interrupted run stopped at.
      //
      // Reached through a pre-dispatch read that failed (#1996): a 3 read *there* is
      // a router already updating, and the install is refused before it is sent. So
      // the grace has no baseline and takes the first poll as the arrival value.
      failPreDispatchReadThen(
          [_at('3', 62), _at('3', 62), _at('1', 0), _at('3', 5)]);

      await buildService().installOta(otaInstance: 3, onProgress: emitted.add);

      // First published reading is the check, not the leftover 62%.
      expect(emitted.first.status, FirmwareAutoUpdateStatus.checking);
      expect(emitted.map((p) => p.rawProgress), isNot(contains(62)));
    });

    test('a leftover 5 that outlasts the grace hands over to the reboot wait',
        () async {
      // The other side of it. After the grace an unchanged value stands on its
      // own — a dispatch that never moved `fwup_state` at all has to end
      // somewhere, and reporting the router's own last word beats a twenty-minute
      // spinner.
      //
      // What that word *means* changed on 2026-09-16: 5 is the reboot, so the
      // ending is `flashing` and the caller waits for the router and then runs
      // `verify()`. A stale 5 therefore costs a recovery wait that resolves
      // itself — the router never went away, `verify()` reads the old version
      // back, and the failure it reports is `bootedOldImage`, which is the true
      // statement about a router that did not update.
      feed([_at('5')]);

      final result = await buildService(
        startupGrace: const Duration(milliseconds: 10),
        ceiling: const Duration(seconds: 5),
      ).installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('a leftover 1 does not let the next 0 mean "no update found"',
        () async {
      // The asymmetry in what a held-back reading is allowed to record. A stale 1
      // is auto-update running its own check when we dispatched; if that reading
      // set `sawChecking`, the 0 that follows it would satisfy the idle arm's
      // "checked and found nothing" condition *inside* the grace, and the install
      // would report "no update found" before `fwupd` had started — the leftover-5
      // bug with one more step in it.
      //
      // Through a failed pre-dispatch read, as above: a 1 read there is refused.
      failPreDispatchReadThen([_at('1'), _at('0'), _at('1'), _at('3', 10)]);

      final result = await buildService(
        startupGrace: const Duration(seconds: 5),
        ceiling: const Duration(milliseconds: 400),
      ).installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('a leftover 4 still buys the disconnect the benefit of the doubt',
        () async {
      // The other half of the asymmetry. The dispatch can land on a router already
      // flashing — auto-update beating us by a second, or the page opened mid-flash
      // before `observe` had read anything — and the reading that says so is held
      // back as stale. It must still record `sawBusy`, because the very next event
      // on a flashing router is the reboot taking the connection with it, and REQ-A6
      // is that this reads as the reboot rather than as "your router is
      // unreachable" at the moment it is doing what was asked.
      // The pre-dispatch read fails, so the first poll is the arrival value and is
      // held back as stale. It is that held-back reading which has to record
      // `sawBusy`. (A 4 read *before* the dispatch is a refusal since #1996, so a
      // baseline of 4 is no longer how this is reached.)
      var reads = 0;
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
        reads++;
        if (reads == 1) throw NetworkError();
        if (reads == 2) return _at('4', 0);
        throw NetworkError();
      });

      final result = await buildService(
        startupGrace: const Duration(seconds: 5),
      ).installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('a state that moves inside the grace is acted on at once', () async {
      // The grace is keyed on the value being *unchanged*, not on the clock: a
      // router that answers the dispatch in 200ms must not have its first real
      // reading held back for the remaining 14.8s.
      feed([_at('0'), _at('5')]);

      final result = await buildService(
        startupGrace: const Duration(seconds: 30),
        ceiling: const Duration(seconds: 5),
      ).installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('a state 0 that outlasts the grace ends the watch, claiming nothing',
        () async {
      // The other side of the same compromise: after the grace an idle router is an
      // idle router, so the watch stops. But it is `idle`, not `noUpdateFound`
      // (#1995): `fwup_state` never moved, so no check was seen to find anything.
      // This is the shape of the firmware defect on `2.0.1.26091319`, where the
      // install trigger was accepted and never consumed.
      feed([_at('0')]);

      final result = await buildService(
        startupGrace: const Duration(milliseconds: 10),
        ceiling: const Duration(seconds: 5),
      ).installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.idle);
    });

    test('progress within one state never falls', () async {
      feed([
        _at('0'),
        _at('3', 40),
        _at('3', 10),
        _at('3', 60),
        _at('4'),
        _at('0')
      ]);

      await buildService().installOta(otaInstance: 3, onProgress: emitted.add);

      // The `4` now carries a percentage — measured on a real flash, which
      // publishes 0 then 50 and holds it. It restarts at 0 rather than continuing
      // from the download's 60 because the two phases do not share a scale, and the
      // title above the bar changes at the same instant, so a bar that reset under
      // "Installing" reads as a new step rather than as a regression.
      expect(emitted.map((p) => p.percent).toList(), [40, 40, 60, 0, null]);
    });
  });

  group('the ways it ends', () {
    test('fwup_state 5 ends the watch as the reboot, keeping the number',
        () async {
      // The sequence a real install produced (2026-09-16): the router flashes and
      // then publishes 5 immediately before it restarts. Ending on `flashing` is
      // what sends the caller into the recovery wait; ending on a failure is what
      // this build used to do, and it drew "Update Failed" over a successful
      // update.
      feed([_at('0'), _at('3', 30), _at('5', 30)]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
      // REQ-A7: the raw value is retrievable from the result, so a diagnostic can
      // report what the router said rather than a rounded-off app word.
      expect(result.rawState, '5');
      expect(result.lastProgress?.rawProgress, 30);
    });

    test('a read that fails after the router got busy is the reboot', () async {
      // REQ-A6. The flash takes the connection with it, so the disconnect *is*
      // the expected next event — surfacing it as a connection error would tell
      // the user their router is unreachable at the exact moment it is doing what
      // they asked.
      // Read 1 is the pre-dispatch read, which must find the router free.
      var reads = 0;
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
        reads++;
        if (reads == 1) return _at('0');
        if (reads == 2) return _at('4', 0);
        throw NetworkError();
      });

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('a read that fails before it got busy is a real error', () async {
      // The same exception, and the opposite verdict, because nothing has been
      // observed that would explain it. Swallowing this one would turn an
      // unreachable router into a firmware update the user is told to wait for.
      when(() => firmware.fetchAutoUpdate()).thenThrow(NetworkError());

      await expectLater(
        buildService().installOta(otaInstance: 3),
        throwsA(isA<NetworkError>()),
      );
    });

    test('a read that fails while only checking is also a real error',
        () async {
      var reads = 0;
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
        reads++;
        if (reads == 1) return _at('0');
        if (reads == 2) return _at('1');
        throw NetworkError();
      });

      await expectLater(
        buildService().installOta(otaInstance: 3),
        throwsA(isA<NetworkError>()),
      );
    });

    test('cmd_failure is a refusal, not an install in progress', () async {
      feed([_at('0')]);
      watch.emit(const OperateResult(
        commandName: 'Download()',
        commandKey: 'install-key-1',
        status: 'Error',
        outputArgs: {},
        errorCode: '7022',
        errorMessage: 'Command failure',
      ));

      await expectLater(
        buildService().installOta(otaInstance: 3),
        throwsA(isA<ServiceError>()),
      );
    });

    test('another command\'s cmd_failure is not this install\'s', () async {
      feed([_at('0'), _at('3', 10)]);
      watch.emit(const OperateResult(
        commandName: 'Download()',
        commandKey: 'some-other-key',
        status: 'Error',
        outputArgs: {},
        errorCode: '7022',
      ));

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('an ordinary OperationComplete is not a refusal', () async {
      feed([_at('0'), _at('3', 10)]);
      // What the bench produces 49ms in: acceptance. Reading it as a result would
      // end the watch before the router had started.
      watch.emit(const OperateResult(
        commandName: 'Download()',
        commandKey: 'install-key-1',
        status: 'Requested',
        outputArgs: {'Status': 'Requested'},
      ));

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('the ceiling ends a router that never got past checking', () async {
      feed([_at('0'), _at('1')]);

      final result = await buildService(
        ceiling: const Duration(milliseconds: 30),
      ).installOta(otaInstance: 3);

      // Not `idle`. Nothing concluded, and saying "no update found" on a timeout
      // is the substitution this whole feature is written to avoid.
      expect(result.verdict, FirmwareInstallVerdict.timedOut);
      expect(result.rawState, '1');
    });

    test('the ceiling on a busy router hands over to the reboot wait',
        () async {
      feed([_at('0'), _at('4')]);

      final result = await buildService(
        ceiling: const Duration(milliseconds: 30),
      ).installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('an unrecognised state keeps polling and never reads as idle',
        () async {
      // REQ-A7's extension room. A sixth `fwup_state` must not stop the loop and
      // must not be reported as "nothing is happening".
      feed([_at('7'), _at('7'), _at('3', 5)]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('an unrecognised state is not a check either (#1995)', () async {
      // An unknown `fwup_state` is drawn as an update in progress (REQ-A7) because
      // it cannot be ruled out being a flash — and for exactly that reason it is no
      // evidence that a check ran, so the 0 that follows it finds nothing. This used
      // to be decided by the notifier from the readings; the verdict says it now.
      feed([_at('0'), _at('9'), _at('0')]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.idle);
    });

    test('an unrecognised state that outlasts the ceiling times out', () async {
      feed([_at('7')]);

      final result = await buildService(
        ceiling: const Duration(milliseconds: 30),
      ).installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.timedOut);
      expect(result.rawState, '7');
    });

    test('the caller can stop it, and it stops reading', () async {
      // The termination condition for "the user left the page". The notifier owns
      // the flag; what is asserted here is that the loop asks before every read,
      // so leaving does not leave a poller running against a rebooting router.
      var reads = 0;
      var cancelled = false;
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
        reads++;
        if (reads >= 2) cancelled = true;
        // Read 1 is the pre-dispatch read, which must find the router free.
        return reads == 1 ? _at('0') : _at('3', reads);
      });

      final result = await buildService(ceiling: const Duration(seconds: 5))
          .installOta(otaInstance: 3, isCancelled: () => cancelled);

      expect(result.verdict, FirmwareInstallVerdict.abandoned);
      expect(reads, 2);
    });
  });

  group('observing an update nobody in this app started', () {
    test('reads the state without dispatching anything', () async {
      // REQ-A6. Auto-update can start a flash on its own, and the page may be
      // opened in the middle of one. Dispatching here would start a *second*
      // install on a router already flashing.
      feed([_at('3', 20), _at('4', 0)]);

      final result = await buildService().observe(onProgress: emitted.add);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
      verifyNever(() =>
          firmware.requestOtaInstall(otaInstance: any(named: 'otaInstance')));
      expect(emitted.first.percent, 20);
    });

    test('takes its first reading immediately', () async {
      // Unlike the install, which waits for `fwupd` to be spawned. Here the
      // router is already busy and the page has nothing to draw until the first
      // read lands, so a poll interval spent waiting is a poll interval of blank
      // screen.
      feed([_at('3', 20)]);

      await buildService(
        busyPollInterval: const Duration(seconds: 30),
        ceiling: const Duration(milliseconds: 200),
      ).observe(onProgress: emitted.add);

      expect(emitted, isNotEmpty);
    });

    test('an idle router is idle, with no grace period', () async {
      // The grace exists to cover a dispatch the router has not acted on yet.
      // Nothing was dispatched here, so a state of 0 means the update ended
      // between the page opening and the first read — and the page needs to stop
      // showing progress at once.
      feed([_at('0')]);

      final result = await buildService(
        startupGrace: const Duration(seconds: 30),
        ceiling: const Duration(seconds: 5),
      ).observe();

      expect(result.verdict, FirmwareInstallVerdict.idle);
    });

    test('subscribes to nothing, because it dispatched nothing', () async {
      // No `commandKey` exists to match a refusal against, so there is nothing
      // this flow could do with the channel. Opening one would leave a
      // subscription on the router for the length of a flash to no purpose.
      feed([_at('0')]);

      await buildService().observe();

      verifyNever(() => awaiter.watchOperationComplete(
          referencePath: any(named: 'referencePath')));
    });

    test('a ceiling it never saw an update reach is not a stall (#1995)',
        () async {
      // `timedOut` fails the page with "the router stopped reporting progress", and
      // that is a sentence about an update of ours. On the observe path there is
      // none: twenty minutes of a check, or of a value this build does not know, is
      // the router not updating as far as this page can tell.
      for (final state in ['1', '7']) {
        feed([_at(state)]);

        final result = await buildService(
          ceiling: const Duration(milliseconds: 30),
        ).observe();

        expect(result.verdict, FirmwareInstallVerdict.idle,
            reason: 'fwup_state=$state for the whole window');
        expect(result.rawState, state);
      }
    });

    test('a check it saw finish is not an answer either (#1995)', () async {
      // `noUpdateFound` answers a question, and on the observe path nobody asked
      // one: the check was the auto-update daemon's.
      feed([_at('1'), _at('0')]);

      final result = await buildService().observe();

      expect(result.verdict, FirmwareInstallVerdict.idle);
    });

    test('a router already rebooting is reported, not swallowed', () async {
      // The observe path has no grace, so the first reading stands. A router at 5
      // is one an auto-update has already flashed, and the page has to say so
      // rather than draw an idle card over a router that is about to disappear.
      feed([_at('5')]);

      final result = await buildService().observe();

      expect(result.verdict, FirmwareInstallVerdict.flashing);
      expect(result.rawState, '5');
    });
  });

  group('the polling cadence', () {
    test('is slower once the router is busy than while it is checking',
        () async {
      // Asserted as an inequality on purpose. The requirement is 1s while
      // checking and 2s while downloading — pinned as constants below — but
      // measuring a wall-clock gap in a unit test measures the machine. What is
      // worth proving here is that the two intervals are used for the states they
      // belong to, i.e. that the loop switches at all.
      Future<int> readsIn(String state) async {
        var reads = 0;
        when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
          reads++;
          // Read 1 is the pre-dispatch read, which must find the router free.
          return reads == 1 ? _at('0') : _at(state, 1);
        });
        await buildService(
          checkingPollInterval: const Duration(milliseconds: 1),
          busyPollInterval: const Duration(milliseconds: 40),
          ceiling: const Duration(milliseconds: 200),
        ).installOta(otaInstance: 3);
        return reads;
      }

      expect(await readsIn('1'), greaterThan(await readsIn('3')));
    });

    test('the production numbers are pinned', () {
      // 1s while checking: the phase is measured to last 1–2 seconds, so a slower
      // poll would routinely miss it entirely and the check would look like a
      // router doing nothing.
      expect(FirmwareInstallService.defaultCheckingPollInterval,
          const Duration(seconds: 1));
      // 2s while downloading or flashing: the phase lasts minutes, and every read
      // is bridge traffic to a router that is busy writing NAND.
      expect(FirmwareInstallService.defaultBusyPollInterval,
          const Duration(seconds: 2));
      // 15s of grace: covers a check that takes longer than the bench's 1–2s on a
      // slow WAN. Too short reports "nothing to install" while the router is
      // still asking.
      expect(FirmwareInstallService.defaultStartupGrace,
          const Duration(seconds: 15));
      // 20 minutes of ceiling: an OTA image over a slow uplink plus the flash.
      // The loop must have an upper bound — a poller with none outlives the page
      // that started it.
      expect(
          FirmwareInstallService.defaultCeiling, const Duration(minutes: 20));
    });
  });

  // ---------------------------------------------------------------------------
  // #1572 — the router can finally name why an install failed.
  // ---------------------------------------------------------------------------
  group('the router names the failure', () {
    /// `fwup_state` readings in order, with an error code attached to each.
    void queue(List<(String, FirmwareUpdateErrorCode)> reads) {
      var i = 0;
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
        final read = reads[i < reads.length ? i : reads.length - 1];
        i++;
        return FirmwareUpdateTestData.autoUpdateModel(
          status: UspFirmwareUpdateService.mapAutoUpdateStatus(
                  FirmwareUpdateTestData.autoUpdate(fwupState: read.$1))
              .status,
          rawState: read.$1,
          errorCode: read.$2,
        );
      });
    }

    test('a failure code at rest becomes failed, not flashing', () async {
      // The measured shape of a failed run: it rests at `state=0`, which is exactly
      // what a reboot looks like from here. Until the error code existed the two were
      // indistinguishable and only the safer claim could be made — so the user waited
      // out a reboot that was never coming.
      queue([
        ('0', FirmwareUpdateErrorCode.none),
        ('4', FirmwareUpdateErrorCode.none),
        ('0', FirmwareUpdateErrorCode.flash),
      ]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.failed);
      expect(result.errorCode, FirmwareUpdateErrorCode.flash);
    });

    test('a failure code at fwup_state=5 outranks the reboot', () async {
      // The one row where #211's table and our own measurement agree exactly. A
      // signature failure cannot be followed by a successful boot into the new image.
      queue([
        ('0', FirmwareUpdateErrorCode.none),
        ('4', FirmwareUpdateErrorCode.none),
        ('5', FirmwareUpdateErrorCode.signature),
      ]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.failed);
      expect(result.errorCode, FirmwareUpdateErrorCode.signature);
      expect(result.rawState, '5');
    });

    test('state 5 with no code is still the reboot', () async {
      // The measured success path, unchanged. This is the arm that reported every
      // successful install as a failure until 2026-09-16, so it gets its own test.
      queue([
        ('0', FirmwareUpdateErrorCode.none),
        ('4', FirmwareUpdateErrorCode.none),
        ('5', FirmwareUpdateErrorCode.none),
      ]);

      final result = await buildService().installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
      expect(result.errorCode, isNull);
    });

    test('a stale code the watch never earned is not reported', () async {
      // The regression guard. The code is persistent and undated — the definition says
      // it survives until the next operation or the next reboot — so an install
      // dispatched onto a router carrying last week's failure must not inherit it.
      // Here the code never moves and the router is never seen working.
      queue([
        ('0', FirmwareUpdateErrorCode.signature),
      ]);

      final result =
          await buildService(startupGrace: const Duration(milliseconds: 10))
              .installOta(otaInstance: 3);

      expect(result.verdict, isNot(FirmwareInstallVerdict.failed));
      expect(result.errorCode, isNull);
    });

    test('a code that moved is this install\'s, with no sighting needed',
        () async {
      // Baseline-and-diff: the pre-dispatch read is the same one the startup grace
      // already takes, so the second baseline costs nothing.
      queue([
        ('0', FirmwareUpdateErrorCode.none),
        ('0', FirmwareUpdateErrorCode.download),
      ]);

      final result =
          await buildService(startupGrace: const Duration(milliseconds: 10))
              .installOta(otaInstance: 3);

      expect(result.verdict, FirmwareInstallVerdict.failed);
      expect(result.errorCode, FirmwareUpdateErrorCode.download);
    });

    test('unknown and unreported codes never fail an install', () async {
      for (final code in [
        FirmwareUpdateErrorCode.unknown,
        FirmwareUpdateErrorCode.unreported,
      ]) {
        queue([
          ('0', FirmwareUpdateErrorCode.none),
          ('4', FirmwareUpdateErrorCode.none),
          ('0', code),
        ]);

        final result = await buildService().installOta(otaInstance: 3);

        expect(result.verdict, FirmwareInstallVerdict.flashing,
            reason: '${code.name} is the absence of a reason, not one');
      }
    });

    test('observe attributes a failure only to a run it saw', () async {
      // No dispatch means no baseline, so the sighting is the only evidence there is.
      queue([
        ('4', FirmwareUpdateErrorCode.none),
        ('0', FirmwareUpdateErrorCode.flash),
      ]);

      final result = await buildService().observe();

      expect(result.verdict, FirmwareInstallVerdict.failed);
      expect(result.errorCode, FirmwareUpdateErrorCode.flash);
    });

    test('observe does not blame a failure on a check it saw (#1995)',
        () async {
      // On the observe path nobody in this app asked for an update, and the
      // auto-update daemon reaches `fwup_state=1` on its own schedule — so a check
      // is no evidence that an update ran. The page has nothing to report, and the
      // verdict says so itself rather than leaving the notifier to discard it.
      queue([
        ('1', FirmwareUpdateErrorCode.none),
        ('0', FirmwareUpdateErrorCode.flash),
      ]);

      final result = await buildService().observe();

      expect(result.verdict, FirmwareInstallVerdict.idle);
      expect(result.errorCode, isNull);
    });

    test('observe does not blame a failure on one unrecognised reading',
        () async {
      // REQ-A7 draws an unknown `fwup_state` as an update in progress, but it is the
      // weakest possible evidence that one was running — so it licenses no failure.
      queue([
        ('7', FirmwareUpdateErrorCode.none),
        ('0', FirmwareUpdateErrorCode.flash),
      ]);

      final result = await buildService().observe();

      expect(result.verdict, FirmwareInstallVerdict.idle);
      expect(result.errorCode, isNull);
    });

    test('observe still blames the reboot after a check it saw', () async {
      // The reading that is itself an update phase. `fwup_state=5` means the image
      // was written, so after a sighting of work it is this watch's run.
      queue([
        ('1', FirmwareUpdateErrorCode.none),
        ('5', FirmwareUpdateErrorCode.signature),
      ]);

      final result = await buildService().observe();

      expect(result.verdict, FirmwareInstallVerdict.failed);
      expect(result.errorCode, FirmwareUpdateErrorCode.signature);
    });

    test('a router parked at state 5 does not self-report a failure', () async {
      // `fwup_state` is persistent, so a killed `fwupd` leaves a 5 behind. The
      // `rebooting` arm used to set `sawBusy` *before* asking whether the code was
      // attributable, so that first reading authorised itself and the page reported a
      // failed update having observed nothing. Judged before the flag is set now.
      queue([
        ('5', FirmwareUpdateErrorCode.signature),
      ]);

      final result = await buildService().observe();

      expect(result.verdict, isNot(FirmwareInstallVerdict.failed),
          reason: 'one reading of a parked state is evidence of nothing');
      expect(result.errorCode, isNull);
    });

    test('a failed verdict cannot be built without a reason', () {
      // The assert on the result: a `failed` verdict is what makes the page say the
      // update failed, so it may not exist without something the router named.
      expect(
          () => FirmwareInstallResult(verdict: FirmwareInstallVerdict.failed),
          throwsA(isA<AssertionError>()));
      expect(
          () => FirmwareInstallResult(
              verdict: FirmwareInstallVerdict.failed,
              errorCode: FirmwareUpdateErrorCode.none),
          throwsA(isA<AssertionError>()));
    });
  });

  // #1996 — the second adapter: an image the user uploaded. What `fwup_state` does
  // during a local install has not been measured, so this adapter keeps the window
  // the notifier used to run — `fwup_error_code` alone, for 60 s — and shares
  // everything else with the OTA adapter: the read before the dispatch, the lock,
  // the verdict and the attribution rule.
  group('the local-file adapter', () {
    /// One reading per call: the first is the pre-dispatch read.
    void codes(List<FirmwareUpdateErrorCode> sequence) {
      var i = 0;
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
        final code = sequence[i < sequence.length ? i : sequence.length - 1];
        i++;
        return FirmwareUpdateTestData.autoUpdateModel(errorCode: code);
      });
    }

    test('dispatches the uploaded image under the lock, and says when',
        () async {
      codes([FirmwareUpdateTestData.autoUpdateModel().errorCode]);
      final order = <String>[];
      when(() => firmware.triggerLocalDownload(
          targetInstance: any(named: 'targetInstance'))).thenAnswer((_) async {
        order.add(lock.isLocked ? 'dispatch (locked)' : 'dispatch (unlocked)');
      });

      await buildService().installLocal(
        targetInstance: 2,
        onDispatching: () => order.add('dispatching'),
        onDispatched: () => order.add('dispatched'),
      );

      expect(order, ['dispatching', 'dispatch (locked)', 'dispatched']);
      verify(() => firmware.triggerLocalDownload(targetInstance: 2)).called(1);
      expect(lock.isLocked, isFalse,
          reason:
              'the window is reads, and nothing in this codebase locks those');
    });

    test('a refusal inside the window is reported without waiting it out',
        () async {
      // Measured on FW `2.0.1.26091601` with a deliberately bad image: the router
      // wrote `fwup_error_code=5` within seconds, left `fwup_state` at 0 and the
      // banks unchanged, and logged nothing. Waiting the window out blind and then a
      // recovery cooldown made a refusal take over two minutes to reach the user.
      codes([FirmwareUpdateErrorCode.none, FirmwareUpdateErrorCode.signature]);
      final started = DateTime.now();

      final result = await buildService(
        localRefusalWindow: const Duration(seconds: 5),
      ).installLocal(targetInstance: 2);

      expect(result.verdict, FirmwareInstallVerdict.failed);
      expect(result.errorCode, FirmwareUpdateErrorCode.signature);
      expect(DateTime.now().difference(started),
          lessThan(const Duration(seconds: 2)));
    });

    test('a window that runs out hands over to the reboot wait', () async {
      // An image the router accepted reports no code, so the window runs out and the
      // caller carries on to the recovery wait exactly as before.
      codes([FirmwareUpdateErrorCode.none]);

      final result = await buildService().installLocal(targetInstance: 2);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
      expect(result.codeBeforeDispatch, FirmwareUpdateErrorCode.none,
          reason:
              'verify() compares against the same baseline after the reboot');
    });

    test('a code that did not move is the previous upload\'s', () async {
      // `fwcc` writes the code at four sites and clears it at none, and the only
      // clear outside `fwupd` runs on boot. Without the diff, one bad image would make
      // every later upload in the same boot report a signature failure.
      codes([FirmwareUpdateErrorCode.signature]);

      final result = await buildService().installLocal(targetInstance: 2);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
    });

    test('a baseline that could not be read attributes nothing', () async {
      var reads = 0;
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async {
        if (reads++ == 0) throw NetworkError();
        return FirmwareUpdateTestData.autoUpdateModel(
            errorCode: FirmwareUpdateErrorCode.signature);
      });

      final result = await buildService().installLocal(targetInstance: 2);

      expect(result.verdict, FirmwareInstallVerdict.flashing);
      expect(result.codeBeforeDispatch, isNull);
      verify(() => firmware.triggerLocalDownload(targetInstance: 2)).called(1);
    });

    test('a router already updating is refused, and nothing is sent', () async {
      // The OTA page may have started an install the manual page's notifier — a
      // different, autoDispose instance — knows nothing about.
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async =>
          FirmwareUpdateTestData.autoUpdateModel(
              status: FirmwareAutoUpdateStatus.installing, rawState: '4'));
      var called = false;

      final result = await buildService().installLocal(
        targetInstance: 2,
        onDispatching: () => called = true,
        onDispatched: () => called = true,
      );

      expect(result.verdict, FirmwareInstallVerdict.alreadyRunning);
      expect(called, isFalse);
      verifyNever(() => firmware.triggerLocalDownload(
          targetInstance: any(named: 'targetInstance')));
    });

    test('the caller can stop it inside the window', () async {
      codes([FirmwareUpdateErrorCode.none]);
      var cancelled = false;

      final result = await buildService(
        localRefusalWindow: const Duration(seconds: 5),
      ).installLocal(
        targetInstance: 2,
        onDispatched: () => cancelled = true,
        isCancelled: () => cancelled,
      );

      expect(result.verdict, FirmwareInstallVerdict.abandoned);
    });

    test('the lock giving up on the dispatch leaves as a TimeoutError',
        () async {
      // The same single site as the OTA adapter (#1831): a `TimeoutError` is a
      // `ServiceError`, so it reaches the failure card through the caller's arm.
      lock = ShortWindowLock();
      when(() => firmware.triggerLocalDownload(
              targetInstance: any(named: 'targetInstance')))
          .thenAnswer((_) => Completer<void>().future);
      codes([FirmwareUpdateErrorCode.none]);

      await expectLater(
        buildService().installLocal(targetInstance: 2),
        throwsA(isA<TimeoutError>()),
      );
      expect(lock.isLocked, isFalse);
    });
  });

  // `verify()`'s post-reboot backstop, on the same rule (#1996).
  group('the failure named since the dispatch', () {
    test('a code that moved is named', () async {
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async =>
          FirmwareUpdateTestData.autoUpdateModel(
              errorCode: FirmwareUpdateErrorCode.flash));

      expect(
          await buildService().failureNamedSince(FirmwareUpdateErrorCode.none),
          FirmwareUpdateErrorCode.flash);
    });

    test('a code that did not move, or no baseline, names nothing', () async {
      when(() => firmware.fetchAutoUpdate()).thenAnswer((_) async =>
          FirmwareUpdateTestData.autoUpdateModel(
              errorCode: FirmwareUpdateErrorCode.flash));
      final service = buildService();

      expect(await service.failureNamedSince(FirmwareUpdateErrorCode.flash),
          isNull);
      expect(await service.failureNamedSince(null), isNull);
    });

    test('a read that fails names nothing, and does not throw', () async {
      when(() => firmware.fetchAutoUpdate()).thenThrow(NetworkError());

      expect(
          await buildService().failureNamedSince(FirmwareUpdateErrorCode.none),
          isNull);
    });
  });
}
