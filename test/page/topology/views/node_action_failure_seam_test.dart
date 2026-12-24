import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/services/usp_node_action_service.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/provider_overrides/mock_common.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/devices_test_data.dart';
import '../../../util/refusal_seam.dart';

class _MockUspNodeActionService extends Mock implements UspNodeActionService {}

class _MockUspClient extends Mock implements UspClient {}

/// What the node page says when a node's command fails, for the error the
/// real [UspNodeActionService] throws from what the router answered (#2169).
///
/// The page reads the router's fault code today: 7022 (not confirmed) says
/// the node may still act, 7002 and 7003 (the router would not send it) say
/// the router refused it. Written before those codes become types in the
/// service, and it needs no edit after. The page is driven as in
/// usp_node_detail_actions_test; only the error comes from the real service.
void main() {
  const devices = 'Device.WiFi.DataElements.Network.Device.';
  const near = 'AA:BB:CC:DD:EE:0A';
  const far = 'AA:BB:CC:DD:EE:0B';

  late _MockUspNodeActionService mockService;

  SlaveNode agent(String mac, String? parent, String name) =>
      DevicesTestData.createWifiSlave(
        deviceId: mac,
        dataElementsId: mac,
        friendlyName: name,
        backhaul: BackhaulInfo(linkType: 'Wi-Fi', parentNodeId: parent),
      ).copyWith(actions: const {NodeAction.reboot, NodeAction.factoryReset});

  MeshNetwork chain() => MeshNetwork(
        master: DevicesTestData.createMaster(),
        slaves: [
          agent(near, DevicesTestData.masterMac, 'Hallway'),
          agent(far, near, 'Garage'),
        ],
      );

  /// The error the real service throws for a reboot of [far] that the router
  /// answers with [thrown] (the string the WASM client throws).
  Future<ServiceError> refusedBy(WidgetTester tester, String thrown) async {
    final usp = _MockUspClient();
    when(() => usp.get(any(), fresh: any(named: 'fresh')))
        .thenAnswer((_) async => {'${devices}2.ID': far});
    when(() => usp.operate(any())).thenThrow(thrown);
    final error = await errorOf(
        tester, () => UspNodeActionService(usp).run(NodeAction.reboot, far));
    return error as ServiceError;
  }

  String refusal(int code) => 'Operate failed: Operation error: '
      '${devices}2.X_LINKSYS_Reboot() refused: Command failure (code: $code)';

  setUpAll(() {
    registerFallbackValue(NodeAction.reboot);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/package_info'),
      (call) async => call.method == 'getAll'
          ? <String, dynamic>{
              'appName': 'PrivacyGUI',
              'packageName': 'com.linksys.privacygui',
              'version': '0.0.0',
              'buildNumber': '0',
            }
          : null,
    );
  });

  setUp(() {
    mockService = _MockUspNodeActionService();
    when(() => mockService.run(any(), any())).thenAnswer((_) async {});
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        LinksysRoute(
          path: '/',
          name: 'test_root',
          builder: (context, state) => const UspNodeDetailView(deviceId: far),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...commonOverrides(),
        devicesDataProvider.overrideWith(() =>
            FixedDevicesDataNotifierForTopology(
                DevicesData(meshNetwork: chain()))),
        uspNodeActionServiceProvider.overrideWithValue(mockService),
        mutationGateProvider.overrideWithValue(MutationGate()),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeJsonConfig.defaultConfig().createLightTheme(),
        routerConfig: router,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> tapAction(WidgetTester tester, String hook) async {
    await tester.tap(
        find.byWidgetPredicate((w) => w is AppButton && w.identifier == hook));
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Every text on screen that names the node: what the page says about it.
  String saidAboutGarage(WidgetTester tester) => <String>{
        for (final w in tester.widgetList<RichText>(find.byType(RichText)))
          if (w.text.toPlainText().contains('Garage') &&
              w.text.toPlainText() != 'Garage')
            w.text.toPlainText(),
      }.join(' | ');

  Future<RefusalSeen> rebootFailing(WidgetTester tester, String thrown) async {
    final error = await refusedBy(tester, thrown);
    when(() => mockService.run(any(), far)).thenAnswer((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      throw error;
    });
    await open(tester);
    final before = saidAboutGarage(tester);
    await tapAction(tester, 'node-detail-reboot');
    await tapAction(tester, 'admin-confirm-action-confirm');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    final after = saidAboutGarage(tester);
    expect(after, isNot(before), reason: 'the page said nothing new');
    return (message: after, logged: '$error');
  }

  /// What the page said for each code, captured before #2169's change.
  const said = <int, RefusalSeen>{
    7022: (
      message:
          'Garage did not confirm the command. It may still act on it, so check the topology before you try again.',
      logged:
          'Device.WiFi.DataElements.Network.Device.2.X_LINKSYS_Reboot() refused: Command failure (code: 7022)',
    ),
    7003: (
      message:
          'Garage: The router refused this command. Please try again in a moment.',
      logged:
          'Device.WiFi.DataElements.Network.Device.2.X_LINKSYS_Reboot() refused: Command failure (code: 7003)',
    ),
    7002: (
      message:
          'Garage: The router refused this command. Please try again in a moment.',
      logged:
          'Device.WiFi.DataElements.Network.Device.2.X_LINKSYS_Reboot() refused: Command failure (code: 7002)',
    ),
    7016: (
      message:
          'Garage: The requested setting could not be found on the router.',
      logged:
          'Device.WiFi.DataElements.Network.Device.2.X_LINKSYS_Reboot() refused: Command failure (code: 7016)',
    ),
  };

  for (final code in said.keys) {
    testWidgets('a reboot the router answers with $code', (tester) async {
      final handle = tester.ensureSemantics();
      final seen = await rebootFailing(tester, refusal(code));

      expect(seen, said[code]);
      handle.dispose();
    });
  }
}
