import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/wifi_client_ui_model.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/statistics/views/sections/stats_wifi_signal_section.dart';
import 'package:privacy_gui/page/statistics/views/sections/stats_wifi_speed_section.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_data_service.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../../mocks/provider_overrides/mock_statistics.dart';
import '../../../../mocks/test_data/devices_test_data.dart';
import '../../../../util/app_test_fonts.dart';
import '../../../../util/dashboard/text_readability_probe.dart';
import '../../../../util/statistics/stats_section_probe.dart';

/// #2104: WiFi Signal Strength and WiFi Client Speed name each client the way
/// Devices does (`ClientDevice.displayName`: the firmware's
/// `X_LINKSYS_FriendlyName`, else the host name, else the MAC). They used the
/// host name, so a phone read `jia-hao-d…` there and `Android_E…` in the
/// Activity Heatmap above them, and a client with no host name had a blank
/// label.
void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

  final locale = supportedLocaleFor('en');

  // Named by the firmware, with a different DHCP host name (the bench phone).
  const namedMac = DevicesTestData.clientMac1;
  // No firmware name and no host name.
  const bareMac = DevicesTestData.clientMac2;

  WifiClientUIModel wifiClient(String mac) => WifiClientUIModel(
        macAddress: mac,
        signalStrength: -45,
        noise: -95,
        lastDataDownlinkRate: 648000,
        lastDataUplinkRate: 6000,
        active: true,
      );

  final devices = DevicesTestData.createDevicesData(
    meshNetwork: DevicesTestData.createSingleNodeNetwork(masterClients: [
      DevicesTestData.createWifiClient(
        mac: namedMac,
        hostName: 'jia-hao-de-S24',
        friendlyName: 'Android_EC361BSM',
      ),
      DevicesTestData.createWifiClient(mac: bareMac, hostName: ''),
    ]),
  );

  final overrides = <Override>[
    wifiDataProvider.overrideWith(() => FixedWifiDataNotifier(WifiData(
          codegenContext: WifiCodegenContext.empty,
          wifiClientMap: {
            namedMac: wifiClient(namedMac),
            bareMac: wifiClient(bareMac),
          },
        ))),
    devicesDataProvider.overrideWith(() => _FixedDevicesData(devices)),
  ];

  // Both sections cut a name over 10 characters to 9 and an ellipsis.
  const namedLabel = 'Android_E…';
  const hostNameLabel = 'jia-hao-d…';
  final bareLabel = '${bareMac.substring(0, 9)}…';

  testWidgets('WiFi Signal Strength labels a client with its displayed name',
      (tester) async {
    await probeSectionOverflow(
      tester,
      section: const StatsWifiSignalSection(),
      screenWidth: 1280,
      locale: locale,
      overrides: overrides,
    );

    expect(find.text(namedLabel), findsOneWidget);
    expect(find.text(hostNameLabel), findsNothing,
        reason: 'the firmware name comes before the DHCP host name');
    expect(find.text(bareLabel), findsOneWidget,
        reason: 'a client with no name falls back to its MAC, not a blank');
  });

  testWidgets('WiFi Client Speed labels a client with its displayed name',
      (tester) async {
    await probeSectionOverflow(
      tester,
      section: const StatsWifiSpeedSection(),
      screenWidth: 1280,
      locale: locale,
      overrides: overrides,
    );

    final labels = tester.widget<AppBarChart>(find.byType(AppBarChart)).xLabels;
    expect(labels, unorderedEquals([namedLabel, bareLabel]));
  });
}

class _FixedDevicesData extends DevicesDataNotifier {
  _FixedDevicesData(this._data);

  final DevicesData _data;

  @override
  Future<DevicesData> build() async => _data;
}
