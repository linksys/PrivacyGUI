import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/instant_admin/_instant_admin.dart';
import 'package:privacy_gui/page/login/views/local_reset_router_password_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/_index.dart';
import '../../../test_data/_index.dart';

const _pageIds = [
  'login-reset-password',
  'login-reset-password-visibility',
  'login-reset-confirm',
  'login-reset-confirm-visibility',
  'login-reset-hint',
  'login-reset-save',
];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late MockRouterPasswordNotifier passwords;

  mockDependencyRegister();

  setUp(() {
    passwords = MockRouterPasswordNotifier();
    // The fields are valid, so Save is on.
    when(passwords.build()).thenReturn(
        RouterPasswordState.fromMap(routerPasswordTestState1)
            .copyWith(isValid: true));
  });

  Future<void> pumpPage(WidgetTester tester) async {
    // Tall enough for Save: off the page, a tap lands on the footer's links.
    tester.view.physicalSize = const Size(1440, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      child: const LocalResetRouterPasswordView(args: {'code': '12345'}),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [routerPasswordProvider.overrideWith(() => passwords)],
      extraRoutes: [
        GoRoute(
          name: RouteNamed.localLoginPassword,
          path: '/${RouteNamed.localLoginPassword}',
          builder: (context, state) => const Text('login page'),
        ),
      ],
    ));
    await tester.pumpAndSettle();
  }

  /// Fills the page in and saves it, by identifiers.
  Future<void> fillAndSave(WidgetTester tester) async {
    for (final (id, text) in [
      ('login-reset-password', 'Linksys123!'),
      ('login-reset-confirm', 'Linksys123!'),
      ('login-reset-hint', 'my hint'),
    ]) {
      await tester.enterText(find.bySemanticsIdentifier(id), text);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.bySemanticsIdentifier('login-reset-save'));
    await tester.pumpAndSettle();
  }

  testWidgets('a test sets the new password and goes on to log in',
      (tester) async {
    when(passwords.setAdminPasswordWithResetCode(any, any, any))
        .thenAnswer((_) async {});
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final found = identifierCounts(_pageIds);
    await fillAndSave(tester);
    final dialog = identifierCounts(['login-reset-result-ok']);
    await tester.tap(find.bySemanticsIdentifier('login-reset-result-ok'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {for (final id in _pageIds) id: 1});
    expect(dialog, {'login-reset-result-ok': 1});
    verify(passwords.setAdminPasswordWithResetCode(
            'Linksys123!', 'my hint', '12345'))
        .called(1);
    expect(find.text('login page'), findsOneWidget);
  });

  // One button, one identifier: the dialog's only button keeps it when the
  // router refuses the password and the button closes the dialog instead.
  testWidgets('a test closes the dialog of a refused password', (tester) async {
    when(passwords.setAdminPasswordWithResetCode(any, any, any))
        .thenAnswer((_) async => throw Exception('refused'));
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await fillAndSave(tester);
    final open = identifierCounts(['login-reset-result-ok']);
    await tester.tap(find.bySemanticsIdentifier('login-reset-result-ok'));
    await tester.pumpAndSettle();
    final closed = identifierCounts(['login-reset-result-ok']);
    semantics.dispose();

    expect(open, {'login-reset-result-ok': 1});
    expect(closed, {'login-reset-result-ok': 0});
    expect(find.text('login page'), findsNothing);
  });
}
