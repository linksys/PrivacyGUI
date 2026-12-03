import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/constants/build_config.dart';
import 'package:privacy_gui/constants/pref_key.dart';
import 'package:privacy_gui/page/login/views/login_cloud_auth_view.dart';
import 'package:privacy_gui/providers/auth/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/auth_notifier_mocks.dart';
import '../../../test_data/gra_session_info_test_data.dart';

final _envIds = [
  for (final env in CloudEnvironment.values) 'login-cloud-env-item-${env.name}',
  'login-cloud-env-save',
];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late MockAuthNotifier auth;

  mockDependencyRegister();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    auth = MockAuthNotifier();
    when(auth.build())
        .thenAnswer((_) async => const AuthState(loginType: LoginType.none));
    when(auth.testSessionAuthentication(
            token: anyNamed('token'), session: anyNamed('session')))
        .thenAnswer((_) async => graSessionInfoActiveTestData);
  });

  Future<void> pumpPage(WidgetTester tester, Map<String, dynamic> args) async {
    tester.view.physicalSize = const Size(1440, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      overrides: [authProvider.overrideWith(() => auth)],
      locale: const Locale('en'),
      child: LoginCloudAuthView(args: args),
    ));
    // The session countdown ticks every second, so the page never settles.
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('a test logs in with the active session by its identifier',
      (tester) async {
    when(auth.cloudLoginAuth(
            token: anyNamed('token'),
            sn: anyNamed('sn'),
            sessionInfo: anyNamed('sessionInfo')))
        .thenAnswer((_) async {});
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, {'token': 'token', 'session': 'session-1'});

    final found = identifierCounts(['login-cloud-env', 'login-cloud-proceed']);
    await tester.tap(find.bySemanticsIdentifier('login-cloud-proceed'));
    await tester.pump(const Duration(seconds: 1));
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {'login-cloud-env': 1, 'login-cloud-proceed': 1});
    verify(auth.cloudLoginAuth(
            token: 'token',
            sn: anyNamed('sn'),
            sessionInfo: graSessionInfoActiveTestData))
        .called(1);
  });

  testWidgets('a test picks a cloud environment by identifiers',
      (tester) async {
    // The picker sets the app's environment, which outlives the test.
    final env = cloudEnvTarget;
    addTearDown(() => cloudEnvTarget = env);
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, {});

    await tester.tap(find.bySemanticsIdentifier('login-cloud-env'));
    await tester.pumpAndSettle();
    final picker = identifierCounts(_envIds);
    await tester.tap(find.bySemanticsIdentifier('login-cloud-env-item-prod'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('login-cloud-env-save'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(picker.values, everyElement(1), reason: '$picker');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(pCloudEnv), CloudEnvironment.prod.name);
  });
}
