import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/instant_device/providers/device_list_provider.dart';
import 'package:privacy_gui/page/instant_device/providers/device_list_state.dart';
import 'package:privacy_gui/page/instant_device/views/select_device_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/device_list_notifier_mock.dart';

const _phone = DeviceListItem(
  deviceId: 'd1',
  name: 'Phone',
  macAddress: 'A4:83:E7:0B:1C:2D',
  isOnline: true,
);
const _laptop = DeviceListItem(
  deviceId: 'd2',
  name: 'Laptop',
  macAddress: '3C:22:FB:10:20:30',
);

// E2E tests locate the picker's controls by these (constitution 11.2, 11.3): a
// device by its MAC, through deviceIdentifierKey.
void main() {
  late MockDeviceListNotifier deviceListNotifier;

  mockDependencyRegister();

  setUp(() {
    deviceListNotifier = MockDeviceListNotifier();
    when(deviceListNotifier.build())
        .thenReturn(const DeviceListState(devices: [_phone, _laptop]));
  });

  testWidgets('each device and its checkbox by its MAC, and the add button',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [deviceListProvider.overrideWith(() => deviceListNotifier)],
      child: const SelectDeviceView(
          args: {'type': 'mac', 'selectMode': 'multiple'}),
    ));
    await tester.pumpAndSettle();

    final problems = {
      for (final id in [
        'device-picker-item-a483e70b1c2d',
        'device-picker-checkbox-a483e70b1c2d',
        'device-picker-item-3c22fb102030',
        'device-picker-checkbox-3c22fb102030',
        'device-picker-add',
      ])
        id: identifierProblem(tester, id),
    };
    await tester
        .tap(find.bySemanticsIdentifier('device-picker-checkbox-3c22fb102030'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(problems.values, everyElement(isNull), reason: '$problems');
    expect(find.text('Add (1)'), findsOneWidget);
  });
}
