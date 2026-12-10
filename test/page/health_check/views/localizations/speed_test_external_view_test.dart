import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/health_check/views/speed_test_external_view.dart';

import '../../../../common/di.dart';
import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';

void main() {
  mockDependencyRegister();

  setUp(() {});

  testLocalizations('SpeedtestExternal - init', (tester, locale) async {
    final widget = testableSingleRoute(
      overrides: [],
      locale: locale,
      child: const SpeedTestExternalView(),
    );
    await tester.pumpWidget(widget);
  });
}
