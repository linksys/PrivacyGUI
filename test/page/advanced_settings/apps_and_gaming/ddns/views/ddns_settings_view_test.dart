import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/dyn_dns_settings.dart';
import 'package:privacy_gui/core/jnap/models/no_ip_settings.dart';
import 'package:privacy_gui/core/jnap/models/tzo_settings.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ddns/providers/ddns_provider.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ddns/providers/ddns_state.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ddns/views/_views.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/config.dart';
import '../../../../../common/di.dart';
import '../../../../../common/semantics_identifiers.dart';
import '../../../../../common/test_responsive_widget.dart';
import '../../../../../common/testable_router.dart';
import '../../../../../mocks/ddns_notifier_spec_mocks.dart';

const _supported = [
  noDNSProviderName,
  dynDNSProviderName,
  tzoDNSProviderName,
  noIPDNSProviderName,
];

DDNSState _state(DDNSProvider provider) => DDNSState(
      supportedProvider: _supported,
      provider: provider,
      status: 'Success',
      ipAddress: '203.0.113.7',
    );

const _dyn = DynDNSProvider(
  settings: DynDNSSettings(
    username: 'user',
    password: 'pass',
    hostName: 'home.example.com',
    isWildcardEnabled: false,
    mode: 'Dynamic',
    isMailExchangeEnabled: true,
    mailExchangeSettings:
        DynDNSMailExchangeSettings(hostName: 'mx.example.com', isBackup: false),
  ),
);

/// Every provider's form has these.
const _accountIds = ['ddns-username', 'ddns-password', 'ddns-hostname'];

/// Only DynDNS's form has these.
const _dynIds = [
  'ddns-system',
  'ddns-mail-exchange',
  'ddns-backup-mx',
  'ddns-wildcard',
];

void main() {
  group('ddnsProviderIdentifierKey', () {
    // The JNAP value, or None, never the label the dropdown shows.
    test('is the provider\'s name in lower case', () {
      expect(ddnsProviderIdentifierKey(dynDNSProviderName), 'dyndns');
      expect(ddnsProviderIdentifierKey(noIPDNSProviderName), 'no-ip');
      expect(ddnsProviderIdentifierKey(tzoDNSProviderName), 'tzo');
      expect(ddnsProviderIdentifierKey(noDNSProviderName), 'none');
    });
  });

  // E2E tests locate the page's controls by these (constitution 11.2, 11.3).
  // The three forms share their account fields' identifiers, as the page
  // shows one form at a time.
  group('identifiers', () {
    late MockDDNSNotifier mockNotifier;

    mockDependencyRegister();

    setUp(() {
      mockNotifier = MockDDNSNotifier();
      when(mockNotifier.getStatus()).thenAnswer((_) async => null);
    });

    Future<void> pumpPage(WidgetTester tester, DDNSProvider provider) async {
      when(mockNotifier.build()).thenReturn(_state(provider));
      await tester.setScreenSize(device1440w);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        child: const DDNSSettingsView(),
        locale: const Locale('en'),
        config: LinksysRouteConfig(noNaviRail: true),
        overrides: [ddnsProvider.overrideWith(() => mockNotifier)],
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('a test picks a provider by its key', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPage(tester, const NoDDNSProvider());

      final closed = identifierCounts(
          ['ddns-provider', 'ddns-status-refresh', ..._accountIds]);
      await tester.tap(find.bySemanticsIdentifier('ddns-provider'));
      await tester.pumpAndSettle();
      final items = identifierCounts([
        for (final p in _supported)
          'ddns-provider-item-${ddnsProviderIdentifierKey(p)}',
      ]);
      await tester.tap(find.bySemanticsIdentifier('ddns-provider-item-tzo'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(closed, {
        'ddns-provider': 1,
        'ddns-status-refresh': 0,
        for (final id in _accountIds) id: 0,
      });
      expect(items.values, everyElement(1), reason: '$items');
      verify(mockNotifier.setProvider(tzoDNSProviderName)).called(1);
    });

    testWidgets('DynDNS has every field, and a test sets its system',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPage(tester, _dyn);

      final found = identifierCounts(
          ['ddns-provider', 'ddns-status-refresh', ..._accountIds, ..._dynIds]);
      await tester.tap(find.bySemanticsIdentifier('ddns-status-refresh'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('ddns-system'));
      await tester.pumpAndSettle();
      final systems = identifierCounts([
        'ddns-system-item-dynamic',
        'ddns-system-item-static',
        'ddns-system-item-custom',
      ]);
      await tester.tap(find.bySemanticsIdentifier('ddns-system-item-static'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      expect(systems.values, everyElement(1), reason: '$systems');
      verify(mockNotifier.getStatus()).called(1);
      final saved = verify(mockNotifier.setProviderSettings(captureAny))
          .captured
          .single as DynDNSSettings;
      expect(saved.mode, 'Static');
    });

    for (final (name, provider) in <(String, DDNSProvider)>[
      (
        'No-IP',
        const NoIPDNSProvider(
            settings: NoIPSettings(
                username: 'user', password: 'pass', hostName: 'home'))
      ),
      (
        'TZO',
        const TzoDNSProvider(
            settings: TZOSettings(
                username: 'user', password: 'pass', hostName: 'home'))
      ),
    ]) {
      testWidgets('$name has the account fields only', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpPage(tester, provider);

        final found = identifierCounts([..._accountIds, ..._dynIds]);
        await tester.enterText(
            find.bySemanticsIdentifier('ddns-hostname'), 'office');
        await tester.pumpAndSettle();
        semantics.dispose();

        expect(found, {
          for (final id in _accountIds) id: 1,
          for (final id in _dynIds) id: 0,
        });
        verify(mockNotifier.setProviderSettings(any)).called(1);
      });
    }
  });
}
