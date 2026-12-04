import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/page/vpn/models/vpn_models.dart';
import 'package:privacy_gui/page/vpn/providers/vpn_provider.dart';
import 'package:privacy_gui/page/vpn/providers/vpn_state.dart';
import 'package:privacy_gui/page/vpn/views/vpn_settings_view.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../test_data/vpn_test_state.dart';

/// The real notifier with its network calls replaced by counters, so the page
/// edits a live `state`.
class _CountingVPNNotifier extends VPNNotifier {
  int saves = 0;
  int tests = 0;

  @override
  VPNState build() => VPNTestState.defaultState;

  @override
  Future<VPNState> fetch([bool force = false, bool statusOnly = false]) async =>
      state;

  @override
  Future<VPNState> save() async {
    saves++;
    return state;
  }

  @override
  Future<VPNState> testVPNConnection() async {
    tests++;
    return VPNTestState.testResultState;
  }
}

List<String> _octets(String id) => [for (var i = 0; i < 4; i++) '$id-octet-$i'];

/// What the page shows before the credentials are edited.
final _pageIds = [
  'vpn-test-again',
  'vpn-credentials-edit',
  'vpn-username',
  'vpn-auth-mode',
  'vpn-gateway',
  'vpn-dns',
  'vpn-ike-mode',
  'vpn-ike-proposal',
  'vpn-esp-proposal',
  ..._octets('vpn-tunneled-user'),
  'vpn-enabled',
  'vpn-auto-connect',
  'page-save',
];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late _CountingVPNNotifier vpn;

  mockDependencyRegister();
  final ServiceHelper mockServiceHelper = getIt.get<ServiceHelper>();

  setUp(() {
    vpn = _CountingVPNNotifier();
    when(mockServiceHelper.isSupportVPN()).thenReturn(true);
  });

  tearDown(() => reset(mockServiceHelper));

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      overrides: [
        vpnProvider.overrideWith(() => vpn),
        accessPolicyProvider.overrideWithValue(AccessPolicy.full),
      ],
      locale: const Locale('en'),
      child: const VPNSettingsPage(),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapId(WidgetTester tester, String id) async {
    await tester.ensureVisible(find.bySemanticsIdentifier(id));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier(id));
    await tester.pumpAndSettle();
  }

  Future<void> enterId(WidgetTester tester, String id, String text) async {
    await tester.enterText(find.bySemanticsIdentifier(id), text);
    await tester.pumpAndSettle();
  }

  testWidgets('a test edits every field by its identifier', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    final closed = identifierCounts([..._pageIds, 'vpn-password']);
    await tapId(tester, 'vpn-credentials-edit');
    final editing = identifierCounts(['vpn-password']);
    await enterId(tester, 'vpn-username', 'alice');
    await enterId(tester, 'vpn-password', 'secret2');
    await enterId(tester, 'vpn-gateway', '203.0.113.7');
    await enterId(tester, 'vpn-dns', 'vpn2.example.com');
    await enterId(tester, 'vpn-ike-proposal', 'aes128-sha1-modp1024');
    await enterId(tester, 'vpn-esp-proposal', 'aes128-sha1');
    await enterId(tester, 'vpn-tunneled-user-octet-3', '99');
    await tapId(tester, 'vpn-enabled');
    await tapId(tester, 'vpn-auto-connect');
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(closed, {for (final id in _pageIds) id: 1, 'vpn-password': 0});
    expect(editing, {'vpn-password': 1});
    final settings = vpn.state.settings;
    expect(settings.isEditingCredentials, isTrue);
    expect(settings.userCredentials?.username, 'alice');
    expect(settings.userCredentials?.secret, 'secret2');
    expect(settings.gatewaySettings?.gatewayAddress, '203.0.113.7');
    expect(settings.gatewaySettings?.dnsName, 'vpn2.example.com');
    expect(settings.gatewaySettings?.ikeProposal, 'aes128-sha1-modp1024');
    expect(settings.gatewaySettings?.espProposal, 'aes128-sha1');
    expect(settings.tunneledUserIP, '10.0.0.99');
    expect(settings.serviceSettings.enabled, isFalse);
    expect(settings.serviceSettings.autoConnect, isFalse);
  });

  testWidgets('a test picks the auth and IKE modes by their keys',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    await tapId(tester, 'vpn-credentials-edit');
    await tapId(tester, 'vpn-auth-mode');
    final authModes = identifierCounts([
      for (final mode in AuthMode.values) 'vpn-auth-mode-item-${mode.name}',
    ]);
    await tapId(tester, 'vpn-auth-mode-item-eap');
    await tapId(tester, 'vpn-ike-mode');
    final ikeModes = identifierCounts([
      for (final mode in IKEMode.values) 'vpn-ike-mode-item-${mode.name}',
    ]);
    await tapId(tester, 'vpn-ike-mode-item-ikev1');
    semantics.dispose();

    expect(authModes, {
      'vpn-auth-mode-item-psk': 1,
      'vpn-auth-mode-item-eap': 1,
      'vpn-auth-mode-item-certificate': 1,
    });
    expect(
        ikeModes, {'vpn-ike-mode-item-ikev1': 1, 'vpn-ike-mode-item-ikev2': 1});
    expect(vpn.state.settings.userCredentials?.authMode, AuthMode.eap);
    expect(vpn.state.settings.gatewaySettings?.ikeMode, IKEMode.ikev1);
  });

  testWidgets('a test answers the save confirmation by identifiers',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    await tapId(tester, 'vpn-auto-connect');
    await tapId(tester, 'page-save');
    final dialog = identifierCounts(['vpn-save-cancel', 'vpn-save-confirm']);
    await tapId(tester, 'vpn-save-cancel');
    final savesAfterCancel = vpn.saves;
    await tapId(tester, 'page-save');
    await tapId(tester, 'vpn-save-confirm');
    semantics.dispose();

    expect(dialog, {'vpn-save-cancel': 1, 'vpn-save-confirm': 1});
    expect(savesAfterCancel, 0);
    expect(vpn.saves, 1);
  });

  testWidgets('a test answers Test Again on a changed page by identifiers',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    await tapId(tester, 'vpn-auto-connect');
    await tapId(tester, 'vpn-test-again');
    final dialog =
        identifierCounts(['vpn-test-save-cancel', 'vpn-test-save-confirm']);
    await tapId(tester, 'vpn-test-save-cancel');
    final testsAfterCancel = vpn.tests;
    await tapId(tester, 'vpn-test-again');
    await tapId(tester, 'vpn-test-save-confirm');
    // The save path confirms once more before writing.
    await tapId(tester, 'vpn-save-confirm');
    semantics.dispose();

    expect(dialog, {'vpn-test-save-cancel': 1, 'vpn-test-save-confirm': 1});
    expect(testsAfterCancel, 0);
    expect(vpn.saves, 1);
    expect(vpn.tests, 1);
  });
}
