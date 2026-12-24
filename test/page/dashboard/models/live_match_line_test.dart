import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/wifi_connection_info.dart';
import 'package:privacy_gui/page/_shared/utils/device_classifier.dart';
import 'package:privacy_gui/page/dashboard/models/live_match_line.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_state.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The line Live writes under a marked item's name (#2145): what made it
/// match, so the map says why it is lit.
void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  group('a search says the field it matched', () {
    final device = GraphNode(
      id: 'client-AA:BB:CC:DD:EE:02',
      name: 'iPhone-15',
      metadata: const {'mac': 'AA:BB:CC:DD:EE:02', 'ip': '192.168.1.102'},
    );
    const drawn = '192.168.1.102 · 5GHz';

    test('nothing for the name, which is on the line above', () {
      expect(liveSearchLine(device, 'iphone', renderedSubtitle: drawn), isNull);
    });

    test('the part of the subtitle it found', () {
      expect(liveSearchLine(device, '192.168.1.10', renderedSubtitle: drawn),
          '192.168.1.102');
      expect(liveSearchLine(device, '5ghz', renderedSubtitle: drawn), '5GHz');
    });

    test('the MAC, when that is what it found', () {
      expect(liveSearchLine(device, 'ee:02', renderedSubtitle: drawn),
          'AA:BB:CC:DD:EE:02');
    });

    test('nothing for a query it does not match, or none', () {
      expect(liveSearchLine(device, 'zzz', renderedSubtitle: drawn), isNull);
      expect(liveSearchLine(device, '  ', renderedSubtitle: drawn), isNull);
    });
  });

  group('a filter says the device\'s value on each dimension set', () {
    final wifi = ClientDevice(
      mac: 'AA:BB:CC:DD:EE:02',
      ip: '192.168.1.102',
      hostName: 'iPhone-15',
      isActive: true,
      connectionType: ConnectionType.wifi,
      wifi: WifiConnectionInfo(
        signalStrength: -45,
        band: '5GHz',
        ssidName: 'HomeNetwork',
      ),
      parentNodeName: 'MX2000',
    );
    final wired = ClientDevice(
      mac: 'AA:BB:CC:DD:EE:01',
      ip: '192.168.1.101',
      hostName: 'Desktop-PC',
      isActive: true,
      connectionType: ConnectionType.wired,
    );

    String? line(ClientDevice device, DeviceFilterConfig filter) =>
        liveFilterLine(device, filter,
            l: l, categoryLabel: (category) => 'category:${category.name}');

    test('one value per dimension', () {
      expect(line(wifi, const DeviceFilterConfig(ssidNames: {'HomeNetwork'})),
          'HomeNetwork');
      expect(line(wifi, const DeviceFilterConfig(bands: {'5GHz'})), '5GHz');
      expect(
          line(wifi,
              const DeviceFilterConfig(signals: {DeviceSignalLevel.excellent})),
          l.signalStrengthDbm('-45'));
      expect(
          line(wifi, const DeviceFilterConfig(nodeIds: {'node-1'})), 'MX2000');
      expect(
          line(wired,
              const DeviceFilterConfig(connections: {ConnectionType.wired})),
          l.ethernet);
      expect(
          line(wifi,
              const DeviceFilterConfig(connections: {ConnectionType.wifi})),
          l.wifi);
      expect(
          line(wifi,
              const DeviceFilterConfig(status: DeviceStatusFilter.online)),
          l.online);
      expect(
          line(
              wifi,
              const DeviceFilterConfig(
                  deviceCategories: {DeviceCategory.phone})),
          'category:${DeviceClassifier.classifyClient(wifi).name}');
    });

    test('at most two, in the order the filter lists them', () {
      expect(
        line(
          wifi,
          const DeviceFilterConfig(
            connections: {ConnectionType.wifi},
            ssidNames: {'HomeNetwork'},
            bands: {'5GHz'},
          ),
        ),
        '${l.wifi} · HomeNetwork',
      );
    });

    test('nothing while no dimension is set', () {
      expect(line(wifi, const DeviceFilterConfig()), isNull);
    });

    test('a value the device does not have is left out', () {
      expect(line(wired, const DeviceFilterConfig(ssidNames: {'HomeNetwork'})),
          isNull);
    });
  });
}
