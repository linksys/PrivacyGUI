import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/health_check/views/speed_test_external_view.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';

/// The channel the in-app browser opens a page through.
const _browser = MethodChannel('com.pichillilorenzo/flutter_inappbrowser');

const _sites = {
  'speed-test-external-cloudflare': 'https://speed.cloudflare.com/',
  'speed-test-external-fast': 'https://www.fast.com',
};

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  mockDependencyRegister();

  // The mobile layout stacks the two buttons and the desktop one puts them
  // side by side; each layout builds them once.
  for (final screen in [device480w, device1440w]) {
    for (final MapEntry(key: id, value: url) in _sites.entries) {
      testWidgets('at ${screen.width.toInt()}px, $id opens $url',
          (tester) async {
        await tester.setScreenSize(screen);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final opened = <String?>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(_browser, (call) async {
          if (call.method == 'open') {
            final request = (call.arguments as Map)['urlRequest'] as Map;
            opened.add(request['url'] as String?);
          }
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(_browser, null));
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(testableSingleRoute(
          locale: const Locale('en'),
          child: const SpeedTestExternalView(),
        ));
        await tester.pumpAndSettle();

        final found = identifierCounts(_sites.keys.toList());
        await tester.tap(find.bySemanticsIdentifier(id));
        await tester.pumpAndSettle();
        // Before any expect: flutter_test checks for a live handle before
        // tear-down runs.
        semantics.dispose();

        expect(found, {for (final id in _sites.keys) id: 1});
        expect(opened, [url]);
      });
    }
  }
}
