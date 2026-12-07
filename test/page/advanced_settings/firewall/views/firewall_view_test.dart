import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/firewall_settings.dart';
import 'package:privacy_gui/page/advanced_settings/firewall/_firewall.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/config.dart';
import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/firewall_notifier_mocks.dart';
import '../../../../mocks/ipv6_port_service_list_notifier_mocks.dart';
import '../../../../test_data/firewall_settings_test_state.dart';

/// Each tab's identifier, with the identifiers of the switches it shows.
const _tabs = {
  'firewall-tab-firewall': ['firewall-spi-ipv4', 'firewall-spi-ipv6'],
  'firewall-tab-vpn-passthrough': [
    'firewall-passthrough-ipsec',
    'firewall-passthrough-pptp',
    'firewall-passthrough-l2tp',
  ],
  'firewall-tab-internet-filters': [
    'firewall-filter-anonymous',
    'firewall-filter-multicast',
    'firewall-filter-nat-redirection',
    'firewall-filter-ident',
  ],
  // Its list's identifiers are in ipv6_port_service_list_view_test.dart.
  'firewall-tab-ipv6-port-services': ['ipv6-rule-add'],
};

// E2E tests locate the page's tabs and switches by these (constitution 11.2,
// 11.3).
void main() {
  late MockFirewallNotifier mockFirewall;
  late MockIpv6PortServiceListNotifier mockIpv6;

  mockDependencyRegister();

  setUp(() {
    final state = FirewallState.fromMap(firewallSettingsTestState);
    mockFirewall = MockFirewallNotifier();
    when(mockFirewall.build()).thenReturn(state);
    when(mockFirewall.fetch(any)).thenAnswer((_) async => state);
    mockIpv6 = MockIpv6PortServiceListNotifier();
    when(mockIpv6.build()).thenReturn(const Ipv6PortServiceListState());
    when(mockIpv6.fetch())
        .thenAnswer((_) async => const Ipv6PortServiceListState());
  });

  Future<void> pumpFirewall(WidgetTester tester) async {
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      child: const FirewallView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [
        firewallProvider.overrideWith(() => mockFirewall),
        ipv6PortServiceListProvider.overrideWith(() => mockIpv6),
      ],
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a test opens each tab and finds its switches by identifiers',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpFirewall(tester);

    final tabs = identifierCounts(_tabs.keys.toList());
    final shown = <String, int>{};
    for (final MapEntry(key: tab, value: controls) in _tabs.entries) {
      await tester.tap(find.bySemanticsIdentifier(tab));
      await tester.pumpAndSettle();
      shown.addAll(identifierCounts(controls));
    }
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(tabs.values, everyElement(1), reason: '$tabs');
    expect(shown.values, everyElement(1), reason: '$shown');
  });

  testWidgets('a switch found by its identifier changes its setting',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpFirewall(tester);

    await tester
        .tap(find.bySemanticsIdentifier('firewall-tab-internet-filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('firewall-filter-multicast'));
    await tester.pumpAndSettle();
    semantics.dispose();

    final settings = verify(mockFirewall.setSettings(captureAny))
        .captured
        .single as FirewallSettings;
    expect(settings.blockMulticast, isTrue);
  });
}
