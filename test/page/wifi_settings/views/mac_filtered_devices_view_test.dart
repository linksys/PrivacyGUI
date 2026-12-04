import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/instant_device/providers/device_list_provider.dart';
import 'package:privacy_gui/page/instant_device/providers/device_list_state.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_provider.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_state.dart';
import 'package:privacy_gui/page/wifi_settings/views/mac_filtered_devices_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/_index.dart';
import '../../../test_data/_index.dart';

/// The one device the deny list holds, `3C:22:FB:E4:4F:18`.
const _device = 'mac-filter-device-3c22fbe44f18';

// E2E tests locate the filtered devices' controls by these (constitution
// 11.2, 11.3). A device's card is keyed by its MAC, through macIdentifierKey.
void main() {
  late MockInstantPrivacyNotifier mockPrivacyNotifier;
  late MockDeviceListNotifier mockDeviceListNotifier;

  mockDependencyRegister();

  setUp(() {
    mockPrivacyNotifier = MockInstantPrivacyNotifier();
    mockDeviceListNotifier = MockDeviceListNotifier();
    when(mockPrivacyNotifier.build())
        .thenReturn(InstantPrivacyState.fromMap(instantPrivacyDenyTestState));
    when(mockDeviceListNotifier.build())
        .thenReturn(DeviceListState.fromMap(deviceListTestState));
  });

  Future<void> pumpView(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      overrides: [
        instantPrivacyProvider.overrideWith(() => mockPrivacyNotifier),
        deviceListProvider.overrideWith(() => mockDeviceListNotifier),
      ],
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      child: const FilteredDevicesView(),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a test adds a MAC address by identifiers', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpView(tester);

    final found = identifierCounts([
      'mac-filter-edit',
      'mac-filter-select-devices',
      'mac-filter-add-device',
      _device,
      'mac-filter-done',
    ]);
    await tester.tap(find.bySemanticsIdentifier('mac-filter-add-device'));
    await tester.pumpAndSettle();
    final dialog = identifierCounts(
        ['mac-filter-add-mac-input', 'dialog-negative', 'dialog-positive']);
    await tester.enterText(
        find.bySemanticsIdentifier('mac-filter-add-mac-input'),
        'AA:BB:CC:DD:EE:FF');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('dialog-positive'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    expect(dialog.values, everyElement(1), reason: '$dialog');
    verify(mockPrivacyNotifier.setSelection(['AA:BB:CC:DD:EE:FF'], true))
        .called(1);
  });

  testWidgets('a test removes a device by identifiers', (tester) async {
    final semantics = tester.ensureSemantics();
    // Copied when the page calls: it clears the list it passes right after.
    List<String>? removed;
    when(mockPrivacyNotifier.removeSelection(any, true)).thenAnswer((call) =>
        removed = List.of(call.positionalArguments.first as List<String>));
    await pumpView(tester);

    await tester.tap(find.bySemanticsIdentifier('mac-filter-edit'));
    await tester.pumpAndSettle();
    final editing =
        identifierCounts(['mac-filter-remove', 'page-cancel', _device]);
    await tester.tap(find.bySemanticsIdentifier(_device));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('mac-filter-remove'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(editing.values, everyElement(1), reason: '$editing');
    expect(removed, ['3C:22:FB:E4:4F:18']);
  });
}
