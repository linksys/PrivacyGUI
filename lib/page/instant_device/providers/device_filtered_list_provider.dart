import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_provider.dart';
import 'package:privacy_gui/core/utils/devices.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/instant_device/providers/device_filtered_list_state.dart';
import 'package:privacy_gui/page/instant_device/providers/device_list_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_list_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';
import 'package:privacy_gui/util/extensions.dart';

final filteredDeviceListProvider = Provider((ref) {
  final config = ref.watch(deviceFilterConfigProvider);
  final deviceListState = ref.watch(deviceListProvider);

  final nodeId = config.nodeFilter;
  final wifiName = config.wifiFilter;
  final band = config.bandFilter;
  final connection = config.connectionFilter;

  final filteredDevices = deviceListState.devices
      .where((device) => connection == device.isOnline)
      .where((device) => device.isOnline
          ? device.isWired ||
              device.ssid.isEmpty ||
              wifiName.contains(device.ssid)
          : true)
      .where((device) {
        if (!device.isOnline) {
          return true;
        }
        if (nodeId.contains(device.upstreamDeviceID)) {
          return true;
        } else {
          return false;
        }
      })
      .where((device) => device.isOnline ? band.contains(device.band) : true)
      .toList();
  return filteredDevices;
});

final deviceFilterConfigProvider =
    NotifierProvider<DeviceFilterConfigNotifier, DeviceFilterConfigState>(
        () => DeviceFilterConfigNotifier());

List<String> deviceFilterWifiNames(WiFiState wifi) => [
      ...wifi.mainWiFi.map((e) => e.ssid).toList().unique(),
      wifi.guestWiFi.ssid,
    ].where((name) => name.isNotEmpty).toList();

class DeviceFilterConfigNotifier extends Notifier<DeviceFilterConfigState> {
  List<String>? _preselectedNodeId;

  bool _seedAgainOnPoll = false;

  @override
  DeviceFilterConfigState build() {
    ref.listen(
      deviceManagerProvider.select((state) => state.nodeDevices.isNotEmpty),
      (_, __) => _seedAgainIfDue(),
    );
    ref.listen(
      wifiListProvider.select((state) => state.mainWiFi.isNotEmpty),
      (_, __) => _seedAgainIfDue(),
    );
    return const DeviceFilterConfigState(
        connectionFilter: true, nodeFilter: [], wifiFilter: [], bandFilter: []);
  }

  void _seedAgainIfDue() {
    if (_seedAgainOnPoll) {
      _seed(_preselectedNodeId, connectionFilter: state.connectionFilter);
    }
  }

  void initFilter({List<String>? preselectedNodeId}) =>
      _seed(preselectedNodeId, connectionFilter: true);

  void _seed(List<String>? preselectedNodeId,
      {required bool connectionFilter}) {
    _preselectedNodeId = preselectedNodeId;
    _seedAgainOnPoll =
        getNodes().isEmpty || ref.read(wifiListProvider).mainWiFi.isEmpty;
    final nodes = List.of(preselectedNodeId ?? getNodes());
    final wifiNames = getWifiNames();
    final bands = getBands(
        preselectedNodeId?.length == 1 ? preselectedNodeId?.first : null);
    final showOrphan = ref
        .read(deviceManagerProvider)
        .externalDevices
        .any((e) => e.isOnline() && e.upstream == null);
    if (showOrphan) {
      nodes.add('');
    }
    state = state.copyWith(
      connectionFilter: connectionFilter,
      nodeFilter: nodes,
      wifiFilter: wifiNames,
      bandFilter: bands,
      showOrphanNodes: showOrphan,
    );
    logger.d('[State]:[DeviceFilter]: ${state.toJson()}');
  }

  List<String> getNodes() {
    return ref
        .read(deviceManagerProvider)
        .nodeDevices
        .map((e) => e.deviceID)
        .toList();
  }

  List<String> getWifiNames() =>
      deviceFilterWifiNames(ref.read(wifiListProvider));

  List<String> getBands([String? deviceUUID]) {
    final deviceManagerState = ref.read(deviceManagerProvider);
    final nodes = deviceManagerState.nodeDevices;
    final target =
        nodes.firstWhereOrNull((device) => device.deviceID == deviceUUID);
    final radios = (target == null
            ? deviceManagerState.externalDevices
            : target.connectedDevices)
        .fold(<String>{}, (radios, device) {
      final radio =
          ref.read(deviceManagerProvider.notifier).getBandConnectedBy(device);
      if (radio.isNotEmpty) {
        radios.add(radio);
      }
      return radios;
    });
    logger.i(
        'Filter<$deviceUUID>:: Collect additional radios from connected devices: $radios');
    return (ref
            .read(dashboardManagerProvider)
            .mainRadios
            .unique((x) => x.band)
            .map((e) => e.band)
            .toList()
          ..addAll(radios)
          ..add('Ethernet'))
        .unique((x) => x);
  }

  void updateConnectionFilter(bool value) {
    state = state.copyWith(connectionFilter: value);
  }

  void updateNodeFilter(List<String> nodes) {
    _seedAgainOnPoll = false;
    state = state.copyWith(nodeFilter: nodes);
  }

  void updateWifiFilter(List<String> wifiNames) {
    _seedAgainOnPoll = false;
    state = state.copyWith(wifiFilter: wifiNames);
  }

  void updateBandFilter(List<String> bands) {
    _seedAgainOnPoll = false;
    state = state.copyWith(bandFilter: bands);
  }
}
