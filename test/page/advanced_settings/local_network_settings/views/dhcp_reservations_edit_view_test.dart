import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/models/lan_settings.dart';
import 'package:privacy_gui/page/advanced_settings/local_network_settings/views/dhcp_reservations_edit_view.dart';

import '../../../../common/config.dart';
import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';

const _item = DHCPReservation(
  description: 'ASTWP-028279',
  ipAddress: '10.216.1.144',
  macAddress: 'A4:83:E7:11:8A:19',
);

const _fieldIds = [
  'dhcp-reservation-name',
  'dhcp-reservation-ip-octet-0',
  'dhcp-reservation-ip-octet-1',
  'dhcp-reservation-ip-octet-2',
  'dhcp-reservation-ip-octet-3',
  'dhcp-reservation-mac',
  'page-save',
];

// E2E tests locate the reservation form's controls by these (constitution
// 11.2, 11.3). They are the reservation dialog's, which the form repeats.
void main() {
  mockDependencyRegister();

  Future<void> pumpEdit(WidgetTester tester, String viewType) async {
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      child: DHCPReservationsEditView(args: {
        'viewType': viewType,
        'routerIp': '10.216.1.1',
        'subnetMask': '255.255.255.0',
        'item': _item,
      }),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a new reservation has every field and no delete',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpEdit(tester, 'add');

    final found = identifierCounts([..._fieldIds, 'dhcp-reservation-delete']);
    semantics.dispose();

    expect(found,
        {for (final id in _fieldIds) id: 1, 'dhcp-reservation-delete': 0});
  });

  testWidgets('a test deletes a reservation by identifiers', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpEdit(tester, 'edit');

    final fields = identifierCounts([..._fieldIds, 'dhcp-reservation-delete']);
    await tester.tap(find.bySemanticsIdentifier('dhcp-reservation-delete'));
    await tester.pumpAndSettle();
    final alert = identifierCounts([
      'dhcp-reservation-delete-cancel',
      'dhcp-reservation-delete-confirm',
    ]);
    await tester
        .tap(find.bySemanticsIdentifier('dhcp-reservation-delete-cancel'));
    await tester.pumpAndSettle();
    final afterCancel = identifierCounts(['dhcp-reservation-delete-confirm']);
    semantics.dispose();

    expect(fields.values, everyElement(1), reason: '$fields');
    expect(alert.values, everyElement(1), reason: '$alert');
    expect(afterCancel, {'dhcp-reservation-delete-confirm': 0});
  });
}
