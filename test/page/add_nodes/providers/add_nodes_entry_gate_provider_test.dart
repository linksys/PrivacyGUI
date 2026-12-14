import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_entry_gate_provider.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_auto_update_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/services/usp_firmware_update_service.dart';

import '../../../mocks/test_data/firmware_update_test_data.dart';

/// The router's `fwup_state` as the firmware service reads it: the first read
/// is the login-time one the app keeps, every later one is [now] — or throws,
/// or does not answer.
class _Router extends Mock implements UspFirmwareUpdateService {
  _Router({
    required this.atLogin,
    this.now,
    this.readFails = false,
    this.answer,
  });

  final FirmwareAutoUpdateUIModel atLogin;
  final FirmwareAutoUpdateUIModel? now;
  final bool readFails;

  /// When set, every read after the first waits on it.
  final Future<FirmwareAutoUpdateUIModel>? answer;
  int reads = 0;

  @override
  Future<FirmwareAutoUpdateUIModel> fetchAutoUpdate() async {
    reads++;
    if (reads == 1) return atLogin;
    if (answer != null) return answer!;
    if (readFails) {
      throw const UnexpectedError(detail: 'the router did not answer');
    }
    return now ?? atLogin;
  }
}

FirmwareAutoUpdateUIModel _fwup(FirmwareAutoUpdateStatus status, String raw) =>
    FirmwareUpdateTestData.autoUpdateModel(status: status, rawState: raw);

final _idle = _fwup(FirmwareAutoUpdateStatus.idle, '0');

void main() {
  /// A session with the app's own reading taken at login, as the dashboard
  /// takes it, and the gate it hands an entry.
  Future<(ProviderContainer, AddNodesEntryGate)> session(_Router router) async {
    final container = ProviderContainer(overrides: [
      uspFirmwareUpdateServiceProvider.overrideWithValue(router),
    ]);
    addTearDown(container.dispose);
    await container.read(firmwareAutoUpdateDataProvider.future);
    return (container, container.read(addNodesEntryGateProvider));
  }

  Future<bool?> mayOpen(_Router router) async {
    final (_, gate) = await session(router);
    return gate.mayOpen();
  }

  group('AddNodesEntryGate - the router is not updating', () {
    test('an idle router lets add nodes open', () async {
      final router = _Router(atLogin: _idle);
      expect(await mayOpen(router), isTrue);
      expect(router.reads, 2, reason: 'the tap reads fwup_state again');
    });

    test(
        'a routine check (fwup_state 1) does not block: the router reaches it '
        'by itself and no reboot follows', () async {
      expect(
          await mayOpen(_Router(
              atLogin: _idle,
              now: _fwup(FirmwareAutoUpdateStatus.checking, '1'))),
          isTrue);
    });

    test('a read that fails lets add nodes open, as before #2017', () async {
      expect(await mayOpen(_Router(atLogin: _idle, readFails: true)), isTrue);
    });
  });

  group('AddNodesEntryGate - the router is updating (REQ-17)', () {
    for (final (status, raw) in [
      (FirmwareAutoUpdateStatus.downloading, '3'),
      (FirmwareAutoUpdateStatus.installing, '4'),
      (FirmwareAutoUpdateStatus.rebooting, '5'),
      (FirmwareAutoUpdateStatus.unknown, '9'),
    ]) {
      test('fwup_state $raw keeps add nodes shut', () async {
        expect(await mayOpen(_Router(atLogin: _idle, now: _fwup(status, raw))),
            isFalse);
      });
    }

    test(
        'an update that began after login is caught: the tap reads again, '
        'not the login-time reading', () async {
      expect(
          await mayOpen(_Router(
              atLogin: _idle,
              now: _fwup(FirmwareAutoUpdateStatus.installing, '4'))),
          isFalse);
    });

    test('an update that ended since login no longer blocks', () async {
      expect(
          await mayOpen(_Router(
              atLogin: _fwup(FirmwareAutoUpdateStatus.installing, '4'),
              now: _idle)),
          isTrue);
    });
  });

  // The tap reads the router for itself and leaves the app's own reading
  // alone. That reading is what the Administration page's auto-update switch
  // and the dashboard's firmware banner show, and both withhold themselves
  // when it is an error; it is re-read only by the dashboard.
  group("AddNodesEntryGate - the app's firmware reading is left alone", () {
    test(
        'a read that fails leaves it as it was, so the auto-update switch '
        'stays', () async {
      final (container, gate) =
          await session(_Router(atLogin: _idle, readFails: true));

      expect(await gate.mayOpen(), isTrue);
      final reading = container.read(firmwareAutoUpdateDataProvider);
      expect(reading.hasError, isFalse);
      expect(reading.valueOrNull, _idle);
    });

    test('a reading taken on a tap is not published', () async {
      final updating = _fwup(FirmwareAutoUpdateStatus.installing, '4');
      final (container, gate) =
          await session(_Router(atLogin: _idle, now: updating));

      expect(await gate.mayOpen(), isFalse);
      expect(container.read(firmwareAutoUpdateDataProvider).valueOrNull, _idle,
          reason: 'it would race the switch\'s own write of the policy');
    });
  });

  group('AddNodesEntryGate - one ask at a time, and not for long', () {
    test(
        'an ask while one is reading is answered null, so its tap does '
        'nothing; the next one after it asks again', () async {
      final answer = Completer<FirmwareAutoUpdateUIModel>();
      final router = _Router(atLogin: _idle, answer: answer.future);
      final (_, gate) = await session(router);

      final first = gate.mayOpen();
      expect(await gate.mayOpen(), isNull);
      answer.complete(_idle);
      expect(await first, isTrue);
      expect(router.reads, 2, reason: 'the second tap read nothing');

      expect(await gate.mayOpen(), isTrue);
      expect(router.reads, 3);
    });

    test(
        'a read that has not answered in ${AddNodesEntryGate.readLimit.inSeconds} '
        's lets add nodes open, as a failed read does', () {
      fakeAsync((async) {
        final router = _Router(
            atLogin: _idle,
            answer: Completer<FirmwareAutoUpdateUIModel>().future);
        final container = ProviderContainer(overrides: [
          uspFirmwareUpdateServiceProvider.overrideWithValue(router),
        ]);
        addTearDown(container.dispose);
        container.read(firmwareAutoUpdateDataProvider);
        async.flushMicrotasks();
        final gate = container.read(addNodesEntryGateProvider);

        bool? answered;
        var done = false;
        gate.mayOpen().then((v) {
          answered = v;
          done = true;
        });
        async.elapse(
            AddNodesEntryGate.readLimit - const Duration(milliseconds: 1));
        expect(done, isFalse, reason: 'still within the limit');
        async.elapse(const Duration(milliseconds: 1));
        expect(done, isTrue);
        expect(answered, isTrue);

        // And the next tap asks again rather than finding the gate held.
        var asked = false;
        gate.mayOpen().then((_) => asked = true);
        async.flushMicrotasks();
        expect(router.reads, 3);
        async.elapse(AddNodesEntryGate.readLimit);
        expect(asked, isTrue);
      });
    });
  });
}
