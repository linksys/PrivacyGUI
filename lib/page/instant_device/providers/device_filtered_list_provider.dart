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
          ? device.isWired || wifiName.contains(device.ssid)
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

/// The networks the device filter offers: each main network name once, then
/// the guest network's. A blank name, as the guest network has before the
/// first poll or on a router without one, is not a network to pick
/// (issue #2089).
List<String> deviceFilterWifiNames(WiFiState wifi) => [
      ...wifi.mainWiFi.map((e) => e.ssid).toList().unique(),
      wifi.guestWiFi.ssid,
    ].where((name) => name.isNotEmpty).toList();

class DeviceFilterConfigNotifier extends Notifier<DeviceFilterConfigState> {
  /// The node the page seeded with: Node Detail seeds with its own.
  List<String>? _preselectedNodeId;

  /// The poll seeds the selection again when it brings the nodes or the
  /// network names: the last seed ran before it did, and nobody has picked a
  /// node, network or band since (issue #2089).
  bool _seedAgainOnPoll = false;

  @override
  DeviceFilterConfigState build() {
    // Seeded before the first poll, the filter selects no node and no network,
    // so it shows no online client: seed it again when the poll brings them.
    // The nodes and the network names arrive through different providers, in
    // an order that depends on which other providers are alive, so either one
    // arriving seeds again.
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

  /// Online or offline stays as the user left it: with offline picked, the
  /// node, network and band chips cannot be changed, so they are still seeded.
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
    // A copy: the preselection seeds again, and the no-node entry added below
    // must not pile up in it.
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

  // A node, network or band the user picked is theirs: polling no longer seeds
  // over it.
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
