import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/wifi_settings/views/wifi_share_detail_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';

// E2E tests copy the password by this (constitution 11.2, 11.3). The
// dashboard's Share WiFi dialog shows this view and passes it nothing, so the
// identifier is fixed and the view's own (issue #1937, Rules).
void main() {
  mockDependencyRegister();

  testWidgets('a test copies the password by its identifier', (tester) async {
    final semantics = tester.ensureSemantics();
    final copied = <String?>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String?);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      child: const Scaffold(
        body: WiFiShareDetailView(ssid: 'MyHome', password: 'Password1'),
      ),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();

    final found = identifierCounts(['wifi-share-copy-password']);
    await tester.tap(find.bySemanticsIdentifier('wifi-share-copy-password'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {'wifi-share-copy-password': 1});
    expect(copied, ['Password1']);
  });
}
