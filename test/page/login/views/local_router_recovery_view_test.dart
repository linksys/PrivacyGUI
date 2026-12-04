import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/instant_admin/_instant_admin.dart';
import 'package:privacy_gui/page/login/views/local_router_recovery_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/_index.dart';
import '../../../test_data/_index.dart';

final _cells = [for (var i = 0; i < 5; i++) 'login-recovery-code-cell-$i'];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  mockDependencyRegister();

  testWidgets('a test enters the recovery code and continues by identifiers',
      (tester) async {
    final passwords = MockRouterPasswordNotifier();
    when(passwords.build())
        .thenReturn(RouterPasswordState.fromMap(routerPasswordTestState1));
    when(passwords.checkRecoveryCode(any)).thenAnswer((_) async => true);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(testableSingleRoute(
      child: const LocalRouterRecoveryView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [routerPasswordProvider.overrideWith(() => passwords)],
      extraRoutes: [
        GoRoute(
          name: RouteNamed.localPasswordReset,
          path: '/${RouteNamed.localPasswordReset}',
          builder: (context, state) => const Text('reset page'),
        ),
      ],
    ));
    await tester.pumpAndSettle();

    final found = identifierCounts(
        ['login-recovery-code', ..._cells, 'login-recovery-continue']);
    for (final (index, cell) in _cells.indexed) {
      await tester.enterText(find.bySemanticsIdentifier(cell), '${index + 1}');
      await tester.pumpAndSettle();
    }
    await tester.tap(find.bySemanticsIdentifier('login-recovery-continue'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    verify(passwords.checkRecoveryCode('12345')).called(1);
    expect(find.text('reset page'), findsOneWidget);
  });
}
