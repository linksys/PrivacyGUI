import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/layouts/desktop_layout.dart';

import '../../../common/di.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';

// Nothing builds a DesktopLayout today; a caller that does names it, and the
// handle that resizes its side panel is {identifier}-resize (constitution
// 11.3).
void main() {
  mockDependencyRegister();

  testWidgets('the resize handle is {identifier}-resize', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      child: const DesktopLayout(
        identifier: 'test-layout',
        sub: SizedBox(),
        child: SizedBox(),
      ),
    ));
    await tester.pumpAndSettle();
    final problem = identifierProblem(tester, 'test-layout-resize');
    semantics.dispose();

    expect(problem, isNull);
  });
}
