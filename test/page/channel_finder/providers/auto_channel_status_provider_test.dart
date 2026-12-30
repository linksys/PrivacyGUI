import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/wifi_band.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/_shared/models/wifi_radio_ui_model.dart';
import 'package:privacy_gui/page/channel_finder/models/auto_channel_status.dart';
import 'package:privacy_gui/page/channel_finder/providers/auto_channel_status_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';

import '../../../mocks/test_data/wifi_settings_test_data.dart';

/// A [wifiDataProvider] that answers [build] with [answer].
class _WifiDataNotifier extends WifiDataNotifier {
  _WifiDataNotifier(this.answer);

  final Future<WifiData> Function() answer;

  @override
  Future<WifiData> build() => answer();
}

WifiData _wifiData(List<WifiRadioUIModel> radios) => WifiData(
      codegenContext: WifiCodegenContext.empty,
      wifiClientMap: const {},
      connectionDetailMap: const {},
      radioModels: radios,
    );

ProviderContainer _container(Future<WifiData> Function() answer) {
  final container = ProviderContainer(overrides: [
    wifiDataProvider.overrideWith(() => _WifiDataNotifier(answer)),
  ]);
  addTearDown(container.dispose);
  return container;
}

void main() {
  final checkedAt = DateTime.utc(2026, 12, 11, 2);

  test('one line per enabled radio of the radios the session holds', () async {
    final container = _container(() async => _wifiData([
          WifiSettingsTestData.createRadioUIModel(
            instancePath: 'Device.WiFi.Radio.2.',
            band: '5GHz',
            channel: 36,
            autoChannelCheckTime: checkedAt,
            autoChannelCheckResult: AutoChannelCheckResult.kept,
          ),
          WifiSettingsTestData.createRadioUIModel(
              band: '2.4GHz', autoChannelEnable: false),
        ]));

    await container.read(wifiDataProvider.future);

    expect(container.read(autoChannelStatusProvider), [
      const AutoChannelStatus(
          band: '2.4GHz',
          wifiBand: WifiBand.ghz2_4,
          kind: AutoChannelStatusKind.off),
      AutoChannelStatus(
          band: '5GHz',
          wifiBand: WifiBand.ghz5,
          kind: AutoChannelStatusKind.kept,
          checkedAt: checkedAt),
    ]);
  });

  test('no lines while the radios load', () {
    final container =
        _container(() => Completer<WifiData>().future); // never answers

    expect(container.read(autoChannelStatusProvider), isEmpty);
  });

  test('no lines when the radios could not be read', () async {
    final container =
        _container(() async => throw const NetworkError(detail: 'timeout'));

    await expectLater(
        container.read(wifiDataProvider.future), throwsA(isA<NetworkError>()));

    expect(container.read(autoChannelStatusProvider), isEmpty);
  });
}
