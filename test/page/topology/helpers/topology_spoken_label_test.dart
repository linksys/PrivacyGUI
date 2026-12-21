import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/utils/oui_lookup.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/system_info_ui_model.dart';
import 'package:privacy_gui/page/topology/helpers/topology_spoken_label.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/test_data/devices_test_data.dart';

/// What a screen reader says for an item on the living map (#2145): its name,
/// what it is, and whether it is online, in the user's language.
void main() {
  setUpAll(() => OuiLookup.initializeForTesting(const {}));
  tearDownAll(OuiLookup.reset);

  const sysInfo = SystemInfoUIModel(
    manufacturer: 'Linksys',
    modelName: 'MR7500',
    hardwareVersion: '1.0',
    serialNumber: 'SN123456',
    softwareVersion: '1.0.16.26013014',
    uptime: 3600,
    totalMemory: 512000,
    freeMemory: 256000,
    cpuUsage: 25,
  );

  final online = DevicesTestData.createWiredClient(hostName: 'Desktop-PC');
  final offline =
      DevicesTestData.createWifiClient(hostName: 'Old-Tablet', isActive: false);
  final topology = UspTopologyBuilder.buildFromMeshNetwork(
    meshNetwork: DevicesTestData.createSingleNodeNetwork(
      master: DevicesTestData.createMaster(friendlyName: 'Home'),
      masterClients: [online, offline],
    ),
    info: sysInfo,
  );
  GraphNode nodeOf(String id) => topology.nodes.singleWhere((n) => n.id == id);

  Future<BuildContext> englishContext(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      }),
    ));
    return context;
  }

  testWidgets('the router is named, called a router, and online',
      (tester) async {
    final context = await englishContext(tester);
    final router = topology.nodes.singleWhere((n) => n.parentId == null);

    expect(
        topologySpokenLabel(context, router), '${router.name}, Router, Online');
  });

  testWidgets('a device is called a device, online or offline', (tester) async {
    final context = await englishContext(tester);

    expect(topologySpokenLabel(context, nodeOf('client-${online.mac}')),
        'Desktop-PC, Device, Online');
    expect(topologySpokenLabel(context, nodeOf('client-${offline.mac}')),
        'Old-Tablet, Device, Offline');
  });
}
