import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/instant_verify/providers/instant_verify_pivot_provider.dart';
import 'package:privacy_gui/page/instant_verify/providers/instant_verify_pivot_state.dart';

class FakeInstantVerifyPivotNotifier extends InstantVerifyPivotNotifier
    with Mock {
  final InstantVerifyPivotState _initialState;

  FakeInstantVerifyPivotNotifier(this._initialState);

  @override
  InstantVerifyPivotState build() => _initialState;

  @override
  Future<void> fetch({bool forceSpeedTest = false}) async {}

  @override
  Future<void> restartRouter() async {}

  @override
  Future<void> triggerFirmwareUpdate() async {}

  @override
  Future<void> deauthClient(String macAddress) async {}

  @override
  Future<bool> changeRadioChannel(String radioID, int channel) async => false;

  @override
  Future<void> disableMacFilter() async {}

  @override
  Future<void> setGuestNetworkEnabled(bool enabled) async {}

  @override
  void loadMockFails() {}
}
