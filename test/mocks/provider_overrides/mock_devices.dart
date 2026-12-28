import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/dhcp_reservation_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/devices/providers/device_detail_provider.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_provider.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_state.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/local_network/providers/dhcp_data_provider.dart';

class FixedDevicesDataNotifier extends DevicesDataNotifier {
  final DevicesData _fixedData;

  FixedDevicesDataNotifier(this._fixedData);

  @override
  Future<DevicesData> build() async => _fixedData;
}

/// The router's devices, swappable mid-test: what a poll or a push does to a
/// page in the app.
class SwitchableDevicesDataNotifier extends DevicesDataNotifier {
  SwitchableDevicesDataNotifier(this._data);

  DevicesData _data;

  @override
  Future<DevicesData> build() async => _data;

  void replace(DevicesData data) {
    _data = data;
    state = AsyncData(data);
  }
}

class FixedDhcpDataNotifier extends DhcpDataNotifier {
  final DhcpData _fixedData;

  FixedDhcpDataNotifier(this._fixedData);

  @override
  Future<DhcpData> build() async => _fixedData;
}

/// Creates a minimal MeshNetwork from a list of ClientDevices.
MeshNetwork _meshNetworkFromClients(List<ClientDevice> clients) {
  return MeshNetwork(
    master: MasterNode(
      deviceId: 'GATEWAY',
      model: 'Test Router',
      manufacturer: 'Test',
      serialNumber: 'SN123',
      softwareVersion: '1.0.0',
      connectedClients: clients,
    ),
    slaves: [],
  );
}

List<Override> devicesListOverrides({
  required List<ClientDevice> devices,
  DeviceFilterConfig filter = const DeviceFilterConfig(),
  DeviceFilterOptions options = const DeviceFilterOptions(),
}) =>
    [
      devicesDataProvider.overrideWith(
        () => FixedDevicesDataNotifier(
          DevicesData(meshNetwork: _meshNetworkFromClients(devices)),
        ),
      ),
      filteredDeviceListProvider.overrideWith((ref) => devices),
      deviceFilterConfigProvider
          .overrideWith((ref) => FixedFilterNotifier(ref, filter)),
      deviceFilterOptionsProvider.overrideWith((ref) => options),
    ];

class FixedFilterNotifier extends DeviceFilterNotifier {
  FixedFilterNotifier(Ref ref, DeviceFilterConfig initial) : super(ref) {
    state = initial;
  }
}

List<Override> deviceDetailOverrides({
  required DeviceDetailState detail,
  List<DhcpReservationUIModel> reservations = const [],
}) =>
    [
      uspDeviceDetailProvider.overrideWith(
        (ref, mac) => detail,
      ),
      devicesDataProvider.overrideWith(
        () => FixedDevicesDataNotifier(
          DevicesData(
            meshNetwork: MeshNetwork(
              master: MasterNode(
                deviceId: 'GATEWAY',
                model: 'Test Router',
                manufacturer: 'Test',
                serialNumber: 'SN123',
                softwareVersion: '1.0.0',
                connectedClients: [],
              ),
              slaves: [],
            ),
          ),
        ),
      ),
      dhcpDataProvider.overrideWith(
        () => FixedDhcpDataNotifier(
          DhcpData(clientModels: const [], reservationModels: reservations),
        ),
      ),
    ];
