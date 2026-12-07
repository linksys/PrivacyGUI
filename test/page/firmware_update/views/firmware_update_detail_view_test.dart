import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_provider.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_state.dart';
import 'package:privacy_gui/page/firmware_update/views/firmware_update_detail_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/firmware_update_notifier_mocks.dart';
import '../../../test_data/firmware_update_test_state.dart';

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  mockDependencyRegister();

  testWidgets('a test starts Update All by its identifier', (tester) async {
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firmware = MockFirmwareUpdateNotifier();
    when(firmware.build()).thenReturn(FirmwareUpdateState.empty());
    when(firmware.getIDStatusRecords())
        .thenReturn(testFirmwareUpdateStatusRecords1);
    when(firmware.getAvailableUpdateNumber()).thenReturn(1);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(testableSingleRoute(
      config: LinksysRouteConfig(column: ColumnGrid(column: 6, centered: true)),
      locale: const Locale('en'),
      overrides: [
        firmwareUpdateProvider.overrideWith(() => firmware),
        accessPolicyProvider.overrideWithValue(AccessPolicy.full),
      ],
      child: const FirmwareUpdateDetailView(),
    ));
    await tester.pumpAndSettle();

    final found = identifierCounts(['firmware-update-all']);
    await tester.tap(find.bySemanticsIdentifier('firmware-update-all'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {'firmware-update-all': 1});
    verify(firmware.updateFirmware()).called(1);
  });
}
