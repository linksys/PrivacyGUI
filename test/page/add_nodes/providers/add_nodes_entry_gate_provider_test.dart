import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_entry_gate_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_auto_update_data_provider.dart';

import '../../../mocks/test_data/firmware_update_test_data.dart';

/// The router's `fwup_state` as the app reads it: the login-time reading, and
/// what a re-read returns now — or throws.
class _Readings extends FirmwareAutoUpdateDataNotifier {
  _Readings({required this.atLogin, this.now, this.readFails = false});

  final FirmwareAutoUpdateUIModel atLogin;
  final FirmwareAutoUpdateUIModel? now;
  final bool readFails;
  int reads = 0;

  @override
  Future<FirmwareAutoUpdateUIModel> build() async => atLogin;

  @override
  Future<FirmwareAutoUpdateUIModel> refresh() async {
    reads++;
    if (readFails) {
      throw const UnexpectedError(detail: 'the router did not answer');
    }
    final reading = now ?? atLogin;
    state = AsyncData(reading);
    return reading;
  }
}

FirmwareAutoUpdateUIModel _fwup(FirmwareAutoUpdateStatus status, String raw) =>
    FirmwareUpdateTestData.autoUpdateModel(status: status, rawState: raw);

final _idle = _fwup(FirmwareAutoUpdateStatus.idle, '0');

void main() {
  Future<(bool, _Readings)> mayOpen(_Readings readings) async {
    final container = ProviderContainer(overrides: [
      firmwareAutoUpdateDataProvider.overrideWith(() => readings),
    ]);
    addTearDown(container.dispose);
    await container.read(firmwareAutoUpdateDataProvider.future);
    final open = await container.read(addNodesEntryGateProvider).mayOpen();
    return (open, readings);
  }

  group('AddNodesEntryGate - the router is not updating', () {
    test('an idle router lets add nodes open', () async {
      final (open, readings) = await mayOpen(_Readings(atLogin: _idle));
      expect(open, isTrue);
      expect(readings.reads, 1, reason: 'the tap reads fwup_state again');
    });

    test(
        'a routine check (fwup_state 1) does not block: the router reaches it '
        'by itself and no reboot follows', () async {
      final (open, _) = await mayOpen(_Readings(
          atLogin: _idle, now: _fwup(FirmwareAutoUpdateStatus.checking, '1')));
      expect(open, isTrue);
    });

    test('a read that fails lets add nodes open, as before #2017', () async {
      final (open, _) =
          await mayOpen(_Readings(atLogin: _idle, readFails: true));
      expect(open, isTrue);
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
        final (open, _) =
            await mayOpen(_Readings(atLogin: _idle, now: _fwup(status, raw)));
        expect(open, isFalse);
      });
    }

    test(
        'an update that began after login is caught: the tap reads again, '
        'not the login-time reading', () async {
      final (open, _) = await mayOpen(_Readings(
          atLogin: _idle,
          now: _fwup(FirmwareAutoUpdateStatus.installing, '4')));
      expect(open, isFalse);
    });

    test('an update that ended since login no longer blocks', () async {
      final (open, _) = await mayOpen(_Readings(
          atLogin: _fwup(FirmwareAutoUpdateStatus.installing, '4'),
          now: _idle));
      expect(open, isTrue);
    });
  });
}
