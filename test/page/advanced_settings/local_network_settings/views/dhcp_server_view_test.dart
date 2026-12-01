import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/advanced_settings/local_network_settings/_local_network_settings.dart';
import 'package:privacy_gui/route/constants.dart';

import '../../../../common/config.dart';
import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/local_network_settings_notifier_mocks.dart';
import '../../../../test_data/local_network_settings_state.dart';

final _fieldIds = [
  'local-network-dhcp-enable',
  for (final octet in [0, 1, 2, 3]) 'local-network-pool-start-octet-$octet',
  'local-network-max-users',
  'local-network-lease-time',
  for (final field in ['dns1', 'dns2', 'dns3', 'wins'])
    for (final octet in [0, 1, 2, 3]) 'local-network-$field-octet-$octet',
  'local-network-dhcp-reservations',
];

// E2E tests locate the DHCP server tab's controls by these (constitution
// 11.2, 11.3).
void main() {
  late MockLocalNetworkSettingsNotifier mockNotifier;

  mockDependencyRegister();

  setUp(() {
    mockNotifier = MockLocalNetworkSettingsNotifier();
    when(mockNotifier.build()).thenReturn(
        LocalNetworkSettingsState.fromMap(mockLocalNetworkSettingsState));
  });

  Future<void> pump(WidgetTester tester, {required bool edited}) async {
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      overrides: [
        localNetworkSettingProvider.overrideWith(() => mockNotifier),
      ],
      extraRoutes: [
        GoRoute(
          name: RoutePath.dhcpReservation,
          path: '/${RoutePath.dhcpReservation}',
          builder: (context, state) => const Text('reservations page'),
        ),
      ],
      child: Scaffold(
        body: SingleChildScrollView(
          child: DHCPServerView(
              isEdited: () => edited, onSaveSettings: () async {}),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('every field has its identifier', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, edited: false);

    final found = identifierCounts(_fieldIds);
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
  });

  testWidgets('a test turns the DHCP server off by its identifier',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, edited: false);

    await tester.tap(find.bySemanticsIdentifier('local-network-dhcp-enable'));
    await tester.pumpAndSettle();
    semantics.dispose();

    final updated = verify(mockNotifier.updateState(captureAny)).captured.single
        as LocalNetworkSettingsState;
    expect(updated.isDHCPEnabled, isFalse);
  });

  testWidgets('with edits, the save prompt\'s buttons have identifiers',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, edited: true);

    final entry = find.bySemanticsIdentifier('local-network-dhcp-reservations');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    final found = identifierCounts([
      'local-network-save-alert-cancel',
      'local-network-save-alert-save',
    ]);
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
  });
}
