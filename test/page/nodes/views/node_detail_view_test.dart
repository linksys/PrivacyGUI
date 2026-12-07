import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/actions/better_action.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_provider.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_state.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/page/instant_device/_instant_device.dart';
import 'package:privacy_gui/page/instant_device/providers/device_filtered_list_state.dart';
import 'package:privacy_gui/page/instant_device/views/device_list_widget.dart';
import 'package:privacy_gui/page/nodes/_nodes.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_list_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';
import 'package:privacygui_widgets/theme/_theme.dart';
import 'package:mockito/mockito.dart';

import '../../../common/_index.dart';
import '../../../common/di.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/device_filter_config_notifier_mocks.dart';
import '../../../mocks/device_manager_notifier_mocks.dart';
import '../../../mocks/firmware_update_notifier_mocks.dart';
import '../../../mocks/wifi_list_notifier_mocks.dart';
import '../../../test_data/device_filter_config_test_state.dart';
import '../../../test_data/device_filtered_list_test_data.dart';
import '../../../test_data/device_manager_test_state.dart';
import '../../../test_data/node_details_data.dart';
import '../../../test_data/wifi_list_test_state.dart';
import '../../../mocks/node_detail_notifier_mocks.dart';

void main() {
  late NodeDetailNotifier mockNodeDetailNotifier;
  late FirmwareUpdateNotifier mockFirmwareUpdateNotifier;
  late DeviceFilterConfigNotifier mockDeviceFilterConfigNotifier;
  late MockDeviceManagerNotifier mockDeviceManagerNotifier;
  late WifiListNotifier mockWifiListNotifier;
  mockDependencyRegister();
  ServiceHelper mockServiceHelper = getIt.get<ServiceHelper>();

  setUp(() {
    mockNodeDetailNotifier = MockNodeDetailNotifier();
    mockFirmwareUpdateNotifier = MockFirmwareUpdateNotifier();
    mockDeviceFilterConfigNotifier = MockDeviceFilterConfigNotifier();
    mockDeviceManagerNotifier = MockDeviceManagerNotifier();
    mockWifiListNotifier = MockWifiListNotifier();
    // when(mockNodeDetailNotifier.isSupportLedBlinking()).thenReturn(true);
    // when(mockNodeDetailNotifier.isSupportLedMode()).thenReturn(true);
    initBetterActions();
  });

  /// NodeDetailView.initState drives deviceFilterConfigProvider.initFilter,
  /// which reads deviceManagerProvider and wifiListProvider. Without these the
  /// real WifiListNotifier builds from an empty dashboardManagerProvider and
  /// dies on `wifiItems.first`, taking the whole test down before any
  /// assertion runs. Same override set as the localizations sibling test.
  List<Override> nodeDetailOverrides() => [
        nodeDetailProvider.overrideWith(() => mockNodeDetailNotifier),
        firmwareUpdateProvider.overrideWith(() => mockFirmwareUpdateNotifier),
        deviceManagerProvider.overrideWith(() => mockDeviceManagerNotifier),
        deviceFilterConfigProvider
            .overrideWith(() => mockDeviceFilterConfigNotifier),
        wifiListProvider.overrideWith(() => mockWifiListNotifier),
        filteredDeviceListProvider.overrideWith((ref) => deviceFilteredTestData
            .map((e) => DeviceListItem.fromMap(e))
            .toList()),
      ];

  void stubNodeDetailState() {
    when(mockNodeDetailNotifier.build())
        .thenReturn(NodeDetailState.fromMap(fakeNodeDetailsState1));
    when(mockFirmwareUpdateNotifier.build())
        .thenReturn(FirmwareUpdateState.empty());
    when(mockDeviceFilterConfigNotifier.build()).thenReturn(
        DeviceFilterConfigState.fromMap(deviceFilterConfigTestState));
    when(mockDeviceManagerNotifier.build())
        .thenReturn(DeviceManagerState.fromMap(deviceManagerCherry7TestState));
    when(mockWifiListNotifier.build())
        .thenReturn(WiFiState.fromMap(wifiListTestState));
    when(mockDeviceManagerNotifier.getBandConnectedBy(any))
        .thenReturn('2.4GHz');
  }

  testResponsiveWidgets('Test node details view with mobile layout',
      (tester) async {
    stubNodeDetailState();
    final widget = testableSingleRoute(
        themeMode: ThemeMode.dark,
        overrides: nodeDetailOverrides(),
        child: const NodeDetailView());
    await tester.pumpWidget(widget);

    final nameFinder = find.text('Router123');
    expect(nameFinder, findsNWidgets(2));
  }, variants: responsiveMobileVariants);
  testResponsiveWidgets('Test node details view with desktop layout',
      (tester) async {
    stubNodeDetailState();
    final widget = testableSingleRoute(
        themeMode: ThemeMode.dark,
        overrides: nodeDetailOverrides(),
        child: const NodeDetailView());
    await tester.pumpWidget(widget);

    BuildContext context = tester.element(find.byType(NodeDetailView));
    final nameFinder = find.text('Router123');
    expect(nameFinder, findsNWidgets(2));

    // fakeNodeDetailsState1 is an MBE70, whose icon class routerMbe7000 is
    // folded into routerMx6200 by _iconMapping. getRouterImage defaults to
    // xl = true, so the view resolves the devices_xl asset, not devices.
    final routerImageFinder =
        find.image(CustomTheme.of(context).images.devices_xl.routerMx6200);
    expect(routerImageFinder, findsOneWidget);
  }, variants: responsiveDesktopVariants);

  // The node light card shows only on a cognitive mesh master that supports
  // LED mode. M63 was missing from the model list (#1847, LinksysWRT#663).
  testWidgets('an M63 master shows the node light card', (tester) async {
    stubNodeDetailState();
    when(mockNodeDetailNotifier.build()).thenReturn(
        NodeDetailState.fromMap(nodeDetailsCherry7TestState)
            .copyWith(modelNumber: 'M63TS-EU'));
    when(mockServiceHelper.isSupportLedMode()).thenReturn(true);
    addTearDown(() => reset(mockServiceHelper));
    // Tall enough that the card, below the details, is on screen.
    await tester.setScreenSize(device1440w.copyWith(height: 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        overrides: nodeDetailOverrides(),
        child: const NodeDetailView()));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('nodeLightSettings')), findsOneWidget);
  });

  // E2E tests locate the page's controls by these (constitution 11.2): the
  // page's buttons and the dialogs they open, in both layouts.
  group('identifiers', () {
    // A cognitive mesh master on MLO that supports the LED modes, blinking
    // and deauth: every control the page has.
    void stubEverything({bool online = true}) {
      stubNodeDetailState();
      when(mockNodeDetailNotifier.build()).thenReturn(
          NodeDetailState.fromMap(nodeDetailsCherry7TestState)
              .copyWith(isMLO: true));
      when(mockDeviceFilterConfigNotifier.build()).thenReturn(
          DeviceFilterConfigState.fromMap(deviceFilterConfigTestState)
              .copyWith(connectionFilter: online));
      when(mockServiceHelper.isSupportLedMode()).thenReturn(true);
      when(mockServiceHelper.isSupportLedBlinking()).thenReturn(true);
      when(mockServiceHelper.isSupportClientDeauth()).thenReturn(true);
      addTearDown(() => reset(mockServiceHelper));
    }

    Future<void> pumpDesktop(WidgetTester tester) async {
      // Tall enough that the node light card, below the details, is on
      // screen.
      await tester.setScreenSize(device1440w.copyWith(height: 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
          locale: const Locale('en'),
          overrides: nodeDetailOverrides(),
          child: const NodeDetailView()));
      await tester.pumpAndSettle();
    }

    Map<String, String?> problemsOf(WidgetTester tester, List<String> ids) =>
        {for (final id in ids) id: identifierProblem(tester, id)};

    Future<void> tapId(WidgetTester tester, String id) async {
      await tester.tap(find.bySemanticsIdentifier(id));
      await tester.pumpAndSettle();
    }

    final wireless = deviceFilteredTestData
        .map((e) => DeviceListItem.fromMap(e))
        .firstWhere((device) => !device.isWired);

    testWidgets('the page\'s buttons, and the name and node light dialogs',
        (tester) async {
      final semantics = tester.ensureSemantics();
      stubEverything();
      await pumpDesktop(tester);

      final page = problemsOf(tester, [
        'node-detail-refresh',
        'node-detail-filters',
        'node-detail-edit-name',
        'node-detail-mlo-capable',
        'node-detail-light',
      ]);
      await tapId(tester, 'node-detail-edit-name');
      final name = problemsOf(tester, ['node-detail-name', 'node-blink-light']);
      await tapId(tester, 'dialog-negative');
      await tapId(tester, 'node-detail-light');
      final light = problemsOf(tester, [
        'node-detail-light-night-mode',
        'node-detail-light-off',
      ]);
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(page.values, everyElement(isNull), reason: '$page');
      expect(name.values, everyElement(isNull), reason: '$name');
      expect(light.values, everyElement(isNull), reason: '$light');
    });

    testWidgets('the disconnect dialog of an online device', (tester) async {
      final semantics = tester.ensureSemantics();
      stubEverything();
      await pumpDesktop(tester);

      await tapId(
          tester, 'device-list-deauth-${deviceIdentifierKey(wireless)}');
      final problems = problemsOf(tester, [
        'node-device-deauth-cancel',
        'node-device-deauth-confirm',
      ]);
      await tapId(tester, 'node-device-deauth-cancel');
      final closed = find.byType(AlertDialog).evaluate().isEmpty;
      semantics.dispose();

      expect(problems.values, everyElement(isNull), reason: '$problems');
      expect(closed, isTrue);
    });

    testWidgets('the delete dialog of an offline device', (tester) async {
      final semantics = tester.ensureSemantics();
      stubEverything(online: false);
      await pumpDesktop(tester);

      await tapId(
          tester, 'device-list-delete-${deviceIdentifierKey(wireless)}');
      final problems = problemsOf(tester, [
        'node-device-delete-cancel',
        'node-device-delete-confirm',
      ]);
      await tapId(tester, 'node-device-delete-cancel');
      final closed = find.byType(AlertDialog).evaluate().isEmpty;
      semantics.dispose();

      expect(problems.values, everyElement(isNull), reason: '$problems');
      expect(closed, isTrue);
    });

    testWidgets('the mobile tabs, and the filters on the devices tab',
        (tester) async {
      final semantics = tester.ensureSemantics();
      stubEverything();
      await tester.setScreenSize(device480w);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
          locale: const Locale('en'),
          overrides: nodeDetailOverrides(),
          child: const NodeDetailView()));
      await tester.pumpAndSettle();

      final tabs = problemsOf(tester, [
        'node-detail-tab-info',
        'node-detail-tab-devices',
        'node-detail-refresh',
      ]);
      await tapId(tester, 'node-detail-tab-devices');
      final devices = problemsOf(tester, ['node-detail-filters']);
      semantics.dispose();

      expect(tabs.values, everyElement(isNull), reason: '$tabs');
      expect(devices.values, everyElement(isNull), reason: '$devices');
    });
  });
}
