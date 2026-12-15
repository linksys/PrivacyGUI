import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/device_info.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_exception.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_provider.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/isp_settings/pnp_isp_auth_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/di.dart';
import '../../../../../common/semantics_identifiers.dart';
import '../../../../../common/testable_router.dart';
import '../../../../../mocks/pnp_notifier_mocks.dart';
import '../../../../../test_data/device_info_test_data.dart';

const _ids = [
  'pnp-isp-auth-password',
  'pnp-isp-auth-password-location',
  'pnp-isp-auth-next',
];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late MockPnpNotifier mockPnpNotifier;

  mockDependencyRegister();

  setUp(() {
    mockPnpNotifier = MockPnpNotifier();
    when(mockPnpNotifier.build()).thenReturn(PnpState(
        deviceInfo:
            NodeDeviceInfo.fromJson(jsonDecode(testDeviceInfo)['output'])));
    when(mockPnpNotifier.checkAdminPassword(any))
        .thenAnswer((_) async => throw ExceptionInvalidAdminPassword());
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(testableSingleRoute(
      child: const PnpIspAuthView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [pnpProvider.overrideWith(() => mockPnpNotifier)],
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the password, its hint and Next have their identifiers',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final found = identifierCounts(_ids);
    semantics.dispose();

    expect(found, {for (final id in _ids) id: 1});
  });

  testWidgets('the hint says where the password is, and closes',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester
        .tap(find.bySemanticsIdentifier('pnp-isp-auth-password-location'));
    await tester.pumpAndSettle();
    final opened = identifierCounts(['pnp-isp-auth-password-location-close']);
    await tester.tap(
        find.bySemanticsIdentifier('pnp-isp-auth-password-location-close'));
    await tester.pumpAndSettle();
    final closed = identifierCounts(['pnp-isp-auth-password-location-close']);
    semantics.dispose();

    expect(opened, {'pnp-isp-auth-password-location-close': 1});
    expect(closed, {'pnp-isp-auth-password-location-close': 0});
  });

  testWidgets('Next logs in with the password typed', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester.enterText(
        find.bySemanticsIdentifier('pnp-isp-auth-password'), 'admin123');
    await tester.tap(find.bySemanticsIdentifier('pnp-isp-auth-next'));
    await tester.pumpAndSettle();
    semantics.dispose();

    verify(mockPnpNotifier.checkAdminPassword('admin123')).called(1);
  });
}
