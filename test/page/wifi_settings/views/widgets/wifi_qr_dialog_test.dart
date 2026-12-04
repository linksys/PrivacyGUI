import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_band.dart';
import 'package:privacy_gui/page/wifi_settings/views/widgets/wifi_qr_dialog.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/util/wifi_credential.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';

// E2E tests close the new QR dialog by this (constitution 11.2, 11.3). Its
// cards carry WiFiQRCards' own `wifi-qr-` identifiers.
void main() {
  mockDependencyRegister();

  testWidgets('a test closes the dialog by its identifier', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late BuildContext opener;
    await tester.pumpWidget(testableSingleRoute(
      child: Builder(builder: (context) {
        opener = context;
        return const SizedBox.shrink();
      }),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();

    showWiFiQRDialog(opener, bands: const [
      WiFiQRBand(
        label: '2.4GHz',
        credential: WiFiCredential(
            ssid: 'MyHome', password: 'Password1', type: SecurityType.wpa),
      ),
    ]);
    await tester.pumpAndSettle();
    final shown = identifierCounts(['wifi-new-qr-close']);
    await tester.tap(find.bySemanticsIdentifier('wifi-new-qr-close'));
    await tester.pumpAndSettle();
    final left = identifierCounts(['wifi-new-qr-close']);
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(shown, {'wifi-new-qr-close': 1});
    expect(left, {'wifi-new-qr-close': 0});
  });
}
