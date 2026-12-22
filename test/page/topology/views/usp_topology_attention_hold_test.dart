import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/services/usp_firmware_update_service.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/cards/usp_network_topology_card.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:privacy_gui/page/topology/views/usp_topology_view.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_add_nodes.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/firmware_update_test_data.dart';
import '../../../mocks/test_data/scenes/topology_scene_data.dart';
import '../../../util/dashboard_page_harness.dart';
import '../../../util/settle.dart';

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

/// The topology page reads the nodes in attention as held across readings,
/// as Live and the dashboard card do (review finding 8).
void main() {
  final mesh = meshNetworkDevicesData.meshNetwork;
  DevicesData at(int rssi) => DevicesData(
        meshNetwork: mesh.copyWith(slaves: [
          mesh.slaves.first.copyWith(
            backhaul: BackhaulInfo(linkType: 'Wi-Fi', signalStrength: rssi),
          ),
        ]),
      );

  testWidgets('a node at the poor threshold keeps one state across readings',
      (tester) async {
    tester.view.physicalSize = const Size(480, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final devices = _Switchable(at(-79));
    await tester.pumpWidget(pageSurfaceHost(
      view: const UspTopologyView(),
      locale: const Locale('en'),
      overrides: [
        ...topologyViewOverrides(
          devicesData: at(-79),
          systemInfoData: testSystemInfoData,
        ),
        devicesDataProvider.overrideWith(() => devices),
        uspFirmwareUpdateServiceProvider.overrideWithValue(FwupReadingService(
            FirmwareUpdateTestData.autoUpdateModel(
                status: FirmwareAutoUpdateStatus.idle, rawState: '0'))),
      ],
    ));
    await settleIgnoringAnimations(tester);
    NodeState meshNodeState() => tester
        .widget<AppTopology>(find.byType(AppTopology))
        .topology!
        .nodes
        .firstWhere((n) => n.styleSlot == TopologySlots.slave)
        .status;
    expect(meshNodeState(), NodeState.alert, reason: 'the premise');

    devices.replace(at(-77));
    await settleIgnoringAnimations(tester);
    expect(meshNodeState(), NodeState.alert);
  });

  testWidgets('and so does its card on the dashboard', (tester) async {
    final devices = _Switchable(at(-79));
    await pumpDashboardPage(tester,
        size: const Size(1280, 1400),
        extraOverrides: [devicesDataProvider.overrideWith(() => devices)]);
    NodeState meshNodeState() => tester
        .widget<AppTopology>(find.descendant(
            of: find.byType(UspNetworkTopologyCard),
            matching: find.byType(AppTopology)))
        .topology!
        .nodes
        .firstWhere((n) => n.styleSlot == TopologySlots.slave)
        .status;
    expect(meshNodeState(), NodeState.alert, reason: 'the premise');

    devices.replace(at(-77));
    await settleIgnoringAnimations(tester);
    expect(meshNodeState(), NodeState.alert);
  });
}
