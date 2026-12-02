import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/utils/icon_device_category.dart';
import 'package:privacy_gui/page/advanced_settings/local_network_settings/providers/local_network_settings_provider.dart';
import 'package:privacy_gui/page/advanced_settings/local_network_settings/providers/local_network_settings_state.dart';
import 'package:privacy_gui/page/instant_device/_instant_device.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/external_device_detail_notifier_mocks.dart';
import '../../../mocks/local_network_settings_notifier_mocks.dart';
import '../../../test_data/device_details_test_state.dart';
import '../../../test_data/local_network_settings_state.dart';

final _kebabCase = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

void main() {
  group('deviceIconIdentifierKey', () {
    test('is the category\'s name in kebab case', () {
      expect(deviceIconIdentifierKey(IconDeviceCategory.phone), 'phone');
      expect(deviceIconIdentifierKey(IconDeviceCategory.gameConsole),
          'game-console');
    });

    test('is kebab case and tells every category apart', () {
      final keys = IconDeviceCategory.values.map(deviceIconIdentifierKey);

      expect(keys, everyElement(matches(_kebabCase)));
      expect(keys.toSet(), hasLength(IconDeviceCategory.values.length));
    });
  });

  // E2E tests locate the page's controls by these (constitution 11.2, 11.3):
  // an icon of the edit dialog by its category, never by its position.
  group('identifiers', () {
    mockDependencyRegister();

    Future<void> pumpDetail(WidgetTester tester) async {
      await tester.setScreenSize(device1440w);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final device = MockExternalDeviceDetailNotifier();
      final localNetwork = MockLocalNetworkSettingsNotifier();
      final state = ExternalDeviceDetailState.fromMap(deviceDetailsTestState1);
      // An MLO device on Wi-Fi shows the MLO button too.
      when(device.build())
          .thenReturn(state.copyWith(item: state.item.copyWith(isMLO: true)));
      when(localNetwork.build()).thenReturn(
          LocalNetworkSettingsState.fromMap(mockLocalNetworkSettingsState));

      await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        overrides: [
          localNetworkSettingProvider.overrideWith(() => localNetwork),
          externalDeviceDetailProvider.overrideWith(() => device),
          accessPolicyProvider.overrideWithValue(AccessPolicy.full),
        ],
        child: const DeviceDetailView(),
      ));
      await tester.pumpAndSettle();
    }

    Map<String, String?> problemsOf(WidgetTester tester, List<String> ids) =>
        {for (final id in ids) id: identifierProblem(tester, id)};

    testWidgets('the page\'s buttons, and the reserve dialog\'s',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpDetail(tester);

      final page = problemsOf(tester, [
        'device-detail-edit',
        'device-detail-mlo-capable',
        'device-detail-reserve-ip',
      ]);
      await tester.tap(find.bySemanticsIdentifier('device-detail-reserve-ip'));
      await tester.pumpAndSettle();
      final dialog = problemsOf(tester, [
        'device-detail-reserve-ip-cancel',
        'device-detail-reserve-ip-confirm',
      ]);
      await tester
          .tap(find.bySemanticsIdentifier('device-detail-reserve-ip-cancel'));
      await tester.pumpAndSettle();
      final closed = find.byType(AlertDialog).evaluate().isEmpty;
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(page.values, everyElement(isNull), reason: '$page');
      expect(dialog.values, everyElement(isNull), reason: '$dialog');
      expect(closed, isTrue);
    });

    testWidgets('the edit dialog\'s name, and each icon by its category',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpDetail(tester);

      await tester.tap(find.bySemanticsIdentifier('device-detail-edit'));
      await tester.pumpAndSettle();
      final dialog = problemsOf(tester, [
        'device-detail-name',
        for (final category in [
          'unknown',
          'ethernet',
          'phone',
          'computer',
          'tv',
          'speaker',
          'camera',
          'doorbell',
          'lock',
          'watch',
          'plug',
          'bulb',
          'vacuum',
          'game-console',
        ])
          'device-detail-icon-$category',
      ]);
      final gameConsole = find.descendant(
        of: find.bySemanticsIdentifier('device-detail-icon-game-console'),
        matching: find.byType(Icon),
      );
      await tester.tap(gameConsole);
      await tester.pumpAndSettle();
      final selectedColor = tester.widget<Icon>(gameConsole).color;
      final primary = Theme.of(tester.element(gameConsole)).colorScheme.primary;
      semantics.dispose();

      expect(dialog.values, everyElement(isNull), reason: '$dialog');
      expect(selectedColor, primary);
    });
  });
}
