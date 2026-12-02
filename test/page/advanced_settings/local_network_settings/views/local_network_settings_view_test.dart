import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/advanced_settings/_advanced_settings.dart';

import '../../../../common/config.dart';
import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/local_network_settings_notifier_mocks.dart';
import '../../../../test_data/local_network_settings_state.dart';

const _tabIds = [
  'local-network-tab-host-name',
  'local-network-tab-lan-ip',
  'local-network-tab-dhcp-server',
];

final _lanIpIds = [
  for (final field in ['ip-address', 'subnet-mask'])
    for (final octet in [0, 1, 2, 3]) 'local-network-$field-octet-$octet',
];

// E2E tests reach each tab, and each field on it, by these (constitution
// 11.2, 11.3): a raw Tab takes no identifier, and its text is translated.
void main() {
  late MockLocalNetworkSettingsNotifier mockNotifier;

  mockDependencyRegister();

  setUp(() {
    mockNotifier = MockLocalNetworkSettingsNotifier();
    final state =
        LocalNetworkSettingsState.fromMap(mockLocalNetworkSettingsState);
    when(mockNotifier.build()).thenReturn(state);
    when(mockNotifier.fetch(fetchRemote: anyNamed('fetchRemote')))
        .thenAnswer((_) async => state);
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      overrides: [
        localNetworkSettingProvider.overrideWith(() => mockNotifier),
      ],
      child: const LocalNetworkSettingsView(),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a test opens each tab by its identifier', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final hostName =
        identifierCounts([..._tabIds, 'local-network-hostname', 'page-save']);
    await tester.tap(find.bySemanticsIdentifier('local-network-tab-lan-ip'));
    await tester.pumpAndSettle();
    final lanIp = identifierCounts(_lanIpIds);
    await tester
        .tap(find.bySemanticsIdentifier('local-network-tab-dhcp-server'));
    await tester.pumpAndSettle();
    final dhcpServer = identifierCounts(['local-network-dhcp-enable']);
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(hostName.values, everyElement(1), reason: '$hostName');
    expect(lanIp.values, everyElement(1), reason: '$lanIp');
    expect(dhcpServer, {'local-network-dhcp-enable': 1});
  });
}
