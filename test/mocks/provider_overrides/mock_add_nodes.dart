/// Provider overrides for `add_nodes_view` (#879), for either entry.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_notifier.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/services/usp_firmware_update_service.dart';

import '../test_data/firmware_update_test_data.dart';

/// Holds [state] and does nothing else: no read of the router on entry, and no
/// action reaches one.
class FixedAddNodesNotifier extends AddNodesNotifier {
  final AddNodesState _fixedState;

  FixedAddNodesNotifier(this._fixedState);

  @override
  AddNodesState build(AddNodesEntry entry) => _fixedState;

  @override
  Future<void> start() async {}

  @override
  Future<void> scan() async {}

  @override
  void toggle(String bleMacAddress) {}

  @override
  Future<void> addSelected() async {}

  @override
  Future<void> cancel() async {}

  @override
  Future<void> recheck() async {}
}

List<Override> addNodesOverrides(AddNodesState state) => [
      addNodesProvider.overrideWith(() => FixedAddNodesNotifier(state)),
    ];

/// The router's own `fwup_state` as an Add nodes entry reads it when tapped
/// (#2017): straight from the firmware service, not from the app's reading.
/// A test that taps an entry without it reaches an unbuilt USP service.
///
/// [reading] defaults to a router that is not updating.
Override addNodesFwupReading([FirmwareAutoUpdateUIModel? reading]) =>
    uspFirmwareUpdateServiceProvider.overrideWithValue(FwupReadingService(
        reading ?? FirmwareUpdateTestData.autoUpdateModel()));

/// Answers every `fwup_state` read with [reading], or waits on [answer] when
/// one is given; nothing else of the firmware service is reached.
class FwupReadingService extends Mock implements UspFirmwareUpdateService {
  FwupReadingService(this.reading, {this.answer});

  final FirmwareAutoUpdateUIModel reading;
  final Future<FirmwareAutoUpdateUIModel>? answer;

  @override
  Future<FirmwareAutoUpdateUIModel> fetchAutoUpdate() =>
      answer ?? Future.value(reading);
}
