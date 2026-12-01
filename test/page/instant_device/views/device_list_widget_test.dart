// The shared device list's delete and deauth buttons with full access.
//
// Instant Devices and Node Detail both render their per-device delete and deauth
// through this widget. These tests pin that the buttons appear exactly when
// their caller asks for them (and deauth only when the router supports it), and
// that each reports the device it was tapped on.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/page/instant_device/providers/device_list_state.dart';
import 'package:privacy_gui/page/instant_device/views/device_list_widget.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';

void main() {
  group('identifierSlug', () {
    test('lower-cases the text and joins its words with hyphens', () {
      expect(identifierSlug('2.4GHz'), '2-4ghz');
      expect(identifierSlug('Ethernet'), 'ethernet');
      expect(identifierSlug('  My Wi-Fi!  '), 'my-wi-fi');
    });

    test('leaves nothing of a text with no Latin letter or digit', () {
      expect(identifierSlug('家裡'), '');
    });
  });

  group('deviceIdentifierKey', () {
    test('is the MAC\'s hex digits, in lower case', () {
      expect(
        deviceIdentifierKey(const DeviceListItem(
            deviceId: 'd1', macAddress: 'A4:83:E7:0B:1C:2D')),
        'a483e70b1c2d',
      );
    });

    test('reads a MAC written with hyphens as the same key', () {
      expect(
        deviceIdentifierKey(const DeviceListItem(
            deviceId: 'd1', macAddress: 'a4-83-e7-0b-1c-2d')),
        'a483e70b1c2d',
      );
    });

    // An old router that does not support GetDevices3 may report no MAC.
    test('is the device ID, in lower case, for a device with no MAC', () {
      expect(
        deviceIdentifierKey(const DeviceListItem(
            deviceId: '9D3F1A2B-0C4E-4F5A-8B6C-7D8E9F0A1B2C')),
        '9d3f1a2b-0c4e-4f5a-8b6c-7d8e9f0a1b2c',
      );
    });

    test('does not depend on the device\'s name', () {
      expect(
        deviceIdentifierKey(const DeviceListItem(
            deviceId: 'd1', name: '客廳電視', macAddress: 'A4:83:E7:0B:1C:2D')),
        'a483e70b1c2d',
      );
    });
  });

  mockDependencyRegister();

  // One wireless, online device keeps every finder unambiguous; deauth is only
  // offered for a wireless one.
  const device = DeviceListItem(
    deviceId: 'd1',
    name: 'Phone',
    isOnline: true,
    isWired: false,
  );

  setUp(() {
    when(serviceHelper.isSupportClientDeauth()).thenReturn(true);
  });

  tearDown(() => reset(serviceHelper));

  Future<void> pumpList(
    WidgetTester tester, {
    List<DeviceListItem> devices = const [device],
    bool isEdit = false,
    bool enableDelete = false,
    bool enableDeauth = false,
    void Function(DeviceListItem)? onItemDelete,
    void Function(DeviceListItem)? onItemDeauth,
    void Function(bool, DeviceListItem)? onItemSelected,
  }) async {
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      overrides: [accessPolicyProvider.overrideWithValue(AccessPolicy.full)],
      child: Scaffold(
        body: DeviceListWidget(
          devices: devices,
          isEdit: isEdit,
          enableDelete: enableDelete,
          enableDeauth: enableDeauth,
          onItemDelete: onItemDelete,
          onItemDeauth: onItemDeauth,
          onItemSelected: onItemSelected,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final deleteIcon = find.byIcon(LinksysIcons.delete);
  final deauthIcon = find.byIcon(LinksysIcons.bidirectional);

  testWidgets('neither button appears unless asked for', (tester) async {
    await pumpList(tester);

    expect(find.text('Phone'), findsOneWidget);
    expect(deleteIcon, findsNothing);
    expect(deauthIcon, findsNothing);
  });

  testWidgets('delete appears when asked for and reports its device',
      (tester) async {
    DeviceListItem? deleted;
    await pumpList(tester,
        enableDelete: true, onItemDelete: (item) => deleted = item);

    await tester.tap(deleteIcon);

    expect(deleted, device);
  });

  testWidgets('deauth appears when asked for and reports its device',
      (tester) async {
    DeviceListItem? deauthed;
    await pumpList(tester,
        enableDeauth: true, onItemDeauth: (item) => deauthed = item);

    await tester.tap(deauthIcon);

    expect(deauthed, device);
  });

  testWidgets('deauth stays hidden when the router does not support it',
      (tester) async {
    when(serviceHelper.isSupportClientDeauth()).thenReturn(false);
    await pumpList(tester, enableDeauth: true, onItemDeauth: (_) {});

    expect(deauthIcon, findsNothing);
  });

  // E2E tests locate the list's controls by these (constitution 11.2, 11.3),
  // keyed by each device's MAC, whichever page shows the list.
  group('identifiers', () {
    const phone = DeviceListItem(
      deviceId: 'd1',
      name: 'Phone',
      macAddress: 'A4:83:E7:0B:1C:2D',
      isOnline: true,
    );
    const laptop = DeviceListItem(
      deviceId: 'd2',
      name: 'Laptop',
      macAddress: '3C:22:FB:10:20:30',
      isOnline: true,
    );

    testWidgets('a card, its checkbox and its buttons, by the device\'s MAC',
        (tester) async {
      final semantics = tester.ensureSemantics();
      DeviceListItem? deleted;
      await pumpList(
        tester,
        devices: const [phone, laptop],
        isEdit: true,
        enableDelete: true,
        enableDeauth: true,
        onItemSelected: (_, __) {},
        onItemDelete: (item) => deleted = item,
        onItemDeauth: (_) {},
      );

      final problems = {
        for (final id in [
          for (final key in ['a483e70b1c2d', '3c22fb102030']) ...[
            'device-list-item-$key',
            'device-list-item-$key-select',
            'device-list-deauth-$key',
            'device-list-delete-$key',
          ],
        ])
          id: identifierProblem(tester, id),
      };
      await tester
          .tap(find.bySemanticsIdentifier('device-list-delete-3c22fb102030'));
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(problems.values, everyElement(isNull), reason: '$problems');
      expect(deleted, laptop);
    });
  });
}
