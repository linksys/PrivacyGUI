import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_provider.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_state.dart';
import 'package:privacy_gui/page/instant_admin/_instant_admin.dart';
import 'package:privacy_gui/page/instant_admin/providers/manual_firmware_update_provider.dart';
import 'package:privacy_gui/page/instant_admin/providers/manual_firmware_update_state.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/firmware_update_notifier_mocks.dart';
import '../../../mocks/manual_firmware_update_notifier_mocks.dart';
import '../../../test_data/firmware_update_test_state.dart';

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late MockFirmwareUpdateNotifier firmwareNotifier;
  late MockManualFirmwareUpdateNotifier manualNotifier;

  mockDependencyRegister();

  setUp(() {
    firmwareNotifier = MockFirmwareUpdateNotifier();
    manualNotifier = MockManualFirmwareUpdateNotifier();
    when(firmwareNotifier.build())
        .thenReturn(FirmwareUpdateState.fromMap(firmwareUpdateTestData));
  });

  Future<void> pumpPage(
      WidgetTester tester, ManualFirmwareUpdateState state) async {
    when(manualNotifier.build()).thenReturn(state);
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [
        firmwareUpdateProvider.overrideWith(() => firmwareNotifier),
        manualFirmwareUpdateProvider.overrideWith(() => manualNotifier),
      ],
      child: const ManualFirmwareUpdateView(),
    ));
    await tester.pumpAndSettle();
  }

  const ids = ['firmware-manual-file', 'firmware-manual-start'];

  testWidgets('with no file: the file button chooses one', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, ManualFirmwareUpdateState());

    final problems = {for (final id in ids) id: identifierProblem(tester, id)};
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(problems.values, everyElement(isNull), reason: '$problems');
  });

  testWidgets('with a file: the same button removes it', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(
      tester,
      ManualFirmwareUpdateState(
        file: FileInfo(
          name: 'FW_LN16_1.0.5.216445_release.img',
          bytes: Uint8List.fromList('bytes'.codeUnits),
        ),
      ),
    );

    final problems = {for (final id in ids) id: identifierProblem(tester, id)};
    await tester.tap(find.bySemanticsIdentifier('firmware-manual-file'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(problems.values, everyElement(isNull), reason: '$problems');
    verify(manualNotifier.removeFile()).called(1);
  });
}
