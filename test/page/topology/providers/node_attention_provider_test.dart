import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/providers/node_attention_provider.dart';

class _Switchable extends DevicesDataNotifier {
  _Switchable(this._data);
  DevicesData _data;

  @override
  Future<DevicesData> build() async => _data;

  void replace(DevicesData data) {
    _data = data;
    state = AsyncData(data);
  }
}

/// The nodes that need attention, held across the router's refreshes, so a
/// reading hovering at the poor threshold does not flip them (review
/// finding 8).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DevicesData reading(int rssi) => DevicesData(
        meshNetwork: MeshNetwork(
          master: MasterNode(deviceId: 'router', model: 'MR7500'),
          slaves: [
            SlaveNode(
              deviceId: 'node',
              dataElementsId: 'node-de',
              model: 'MX2000',
              connectedClients: const [],
              backhaul: BackhaulInfo(linkType: 'Wi-Fi', signalStrength: rssi),
            ),
          ],
        ),
      );

  test('a node held in attention stays until it reads a margin above',
      () async {
    final devices = _Switchable(reading(-79));
    final container = ProviderContainer(
        overrides: [devicesDataProvider.overrideWith(() => devices)]);
    addTearDown(container.dispose);
    container.listen(nodeAttentionProvider, (_, __) {});
    await container.read(devicesDataProvider.future);
    expect(container.read(nodeAttentionProvider), {'node'});

    devices.replace(reading(-77));
    expect(container.read(nodeAttentionProvider), {'node'},
        reason: 'held: just above the threshold');

    devices.replace(reading(-74));
    expect(container.read(nodeAttentionProvider), isEmpty,
        reason: 'a margin above it, it leaves');

    devices.replace(reading(-77));
    expect(container.read(nodeAttentionProvider), isEmpty,
        reason: 'and from outside, -77 does not bring it back');
  });
}
