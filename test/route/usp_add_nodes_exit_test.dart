import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/router_provider.dart';

/// Counts the reads of the devices the route asks for, and does nothing else.
class _RecordingDevicesDataNotifier extends DevicesDataNotifier {
  int refetches = 0;

  @override
  Future<DevicesData> build() async => DevicesData(
        meshNetwork: MeshNetwork(
          master: MasterNode(
            deviceId: 'GATEWAY',
            model: 'M60',
            manufacturer: 'Linksys',
            serialNumber: 'SN',
            softwareVersion: '2.0.3',
            connectedClients: [],
          ),
          slaves: [],
        ),
      );

  @override
  Future<void> refetch() async => refetches++;
}

/// The topology's add-nodes route as the app declares it, found in the real
/// tree so the `onExit` under test is the one that ships.
GoRoute _addNodesRoute() {
  GoRoute? found;
  void walk(RouteBase route) {
    if (route is GoRoute && route.name == RouteNamed.addNodes) found = route;
    route.routes.forEach(walk);
  }

  walk(uspDashboardRoute);
  if (found == null) throw StateError('no addNodes route in uspDashboardRoute');
  return found!;
}

void main() {
  // Leaving re-reads the devices, so a node that joined after the user left is
  // drawn as a node (#2012).
  testWidgets('leaving the topology\'s add nodes reads the devices again',
      (tester) async {
    final devices = _RecordingDevicesDataNotifier();
    final real = _addNodesRoute();
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('topology')),
          routes: [
            // The real onExit, without the page: its flow reads the router.
            GoRoute(
              name: real.name,
              path: real.path,
              onExit: real.onExit,
              builder: (context, state) =>
                  const Scaffold(body: Text('add nodes')),
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [devicesDataProvider.overrideWith(() => devices)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();

    router.pushNamed(RouteNamed.addNodes);
    await tester.pumpAndSettle();
    expect(find.text('add nodes'), findsOneWidget);
    expect(devices.refetches, 0, reason: 'not before the page is left');

    router.pop();
    await tester.pumpAndSettle();

    expect(find.text('topology'), findsOneWidget);
    expect(devices.refetches, 1);
  });
}
