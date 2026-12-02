import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_provider.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_state.dart';
import 'package:privacy_gui/page/instant_admin/_instant_admin.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/firmware_update_notifier_mocks.dart';
import '../../../mocks/power_table_notifier_mocks.dart';
import '../../../mocks/router_password_notifier_mocks.dart';
import '../../../mocks/timezone_notifier_mocks.dart';
import '../../../test_data/firmware_update_test_state.dart';
import '../../../test_data/power_table_test_state.dart';
import '../../../test_data/router_password_test_state.dart';
import '../../../test_data/timezone_test_state.dart';

void main() {
  group('regionIdentifierKey', () {
    // The enum's code, never the translated country name the list shows.
    test('is the region\'s code', () {
      expect(regionIdentifierKey(PowerTableCountries.twn), 'twn');
      expect(regionIdentifierKey(PowerTableCountries.eee), 'eee');
    });

    test('is kebab case and tells every region apart', () {
      final keys = PowerTableCountries.values.map(regionIdentifierKey).toList();

      expect(keys, everyElement(matches(RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$'))));
      expect(keys.toSet(), hasLength(keys.length));
    });
  });

  // E2E tests locate the page's controls by these (constitution 11.2, 11.3).
  group('identifiers', () {
    late MockPowerTableNotifier powerTable;

    mockDependencyRegister();

    Future<void> pumpAdmin(WidgetTester tester) async {
      await tester.setScreenSize(device1440w);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final routerPassword = MockRouterPasswordNotifier();
      final timezone = MockTimezoneNotifier();
      final firmware = MockFirmwareUpdateNotifier();
      powerTable = MockPowerTableNotifier();
      when(routerPassword.build())
          .thenReturn(RouterPasswordState.fromMap(routerPasswordTestState1));
      when(routerPassword.fetch()).thenAnswer((_) async {});
      when(timezone.build())
          .thenReturn(TimezoneState.fromMap(timezoneTestState));
      when(timezone.fetch()).thenAnswer((_) async {});
      when(firmware.build())
          .thenReturn(FirmwareUpdateState.fromMap(firmwareUpdateTestData));
      final regions = PowerTableState.fromMap(powerTableTestState)
          .copyWith(isPowerTableSelectable: true);
      when(powerTable.build()).thenReturn(regions);
      when(powerTable.save(any)).thenAnswer((_) async => regions);

      await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        overrides: [
          routerPasswordProvider.overrideWith(() => routerPassword),
          timezoneProvider.overrideWith(() => timezone),
          firmwareUpdateProvider.overrideWith(() => firmware),
          powerTableProvider.overrideWith(() => powerTable),
          accessPolicyProvider.overrideWithValue(AccessPolicy.full),
          isRemoteLoginProvider.overrideWithValue(false),
        ],
        child: const InstantAdminView(),
      ));
      await tester.pumpAndSettle();
    }

    Map<String, String?> problemsOf(WidgetTester tester, List<String> ids) =>
        {for (final id in ids) id: identifierProblem(tester, id)};

    testWidgets('the page\'s cards, switch and buttons', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpAdmin(tester);

      final page = problemsOf(tester, [
        'admin-change-password',
        'admin-password',
        'admin-password-visibility',
        'admin-auto-firmware-update',
        'admin-manual-firmware-update',
        'admin-timezone',
        'admin-transmit-region',
      ]);
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(page.values, everyElement(isNull), reason: '$page');
    });

    testWidgets('the password dialog\'s fields', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpAdmin(tester);

      await tester.tap(find.bySemanticsIdentifier('admin-change-password'));
      await tester.pumpAndSettle();
      final dialog = problemsOf(tester, [
        'admin-new-password',
        'admin-new-password-visibility',
        'admin-confirm-password',
        'admin-confirm-password-visibility',
        'admin-password-hint',
      ]);
      semantics.dispose();

      expect(dialog.values, everyElement(isNull), reason: '$dialog');
    });

    testWidgets('the transmit region dialog saves from its ok button',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpAdmin(tester);

      await tester.tap(find.bySemanticsIdentifier('admin-transmit-region'));
      await tester.pumpAndSettle();
      final dialog = problemsOf(
          tester, ['admin-transmit-region-cancel', 'admin-transmit-region-ok']);
      await tester.tap(find.bySemanticsIdentifier('admin-transmit-region-ok'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(dialog.values, everyElement(isNull), reason: '$dialog');
      verify(powerTable.save(PowerTableCountries.twn)).called(1);
    });
  });
}
