import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_item.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_list_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';
import 'package:privacy_gui/page/wifi_settings/views/wifi_list_simple_mode_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/_index.dart';
import '../../../test_data/_index.dart';

const _ids = [
  'wifi-simple-name',
  'wifi-simple-password',
  'wifi-simple-security-mode',
];

// E2E tests locate the simple mode's controls by these (constitution 11.2,
// 11.3). The list shows the simple mode's one network in a card of its own,
// so they are fixed.
void main() {
  late MockWifiListNotifier mockNotifier;
  final simple = WiFiState.fromMap(wifiListTestState).copyWith(
    isSimpleMode: true,
  );

  mockDependencyRegister();

  setUp(() {
    mockNotifier = MockWifiListNotifier();
    when(mockNotifier.build()).thenReturn(simple);
  });

  Future<void> pumpView(
    WidgetTester tester, {
    Function(String)? onWifiNameEdited,
    Function(WifiSecurityType)? onSecurityTypeChanged,
  }) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      overrides: [wifiListProvider.overrideWith(() => mockNotifier)],
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      child: SimpleModeView(
        onWifiNameEdited: onWifiNameEdited,
        onSecurityTypeChanged: onSecurityTypeChanged,
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a test edits the name by identifiers', (tester) async {
    final semantics = tester.ensureSemantics();
    String? edited;
    await pumpView(tester, onWifiNameEdited: (value) => edited = value);

    final found = identifierCounts(_ids);
    await tester.tap(find.bySemanticsIdentifier('wifi-simple-name'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.bySemanticsIdentifier('wifi-ssid-name-input'), 'MyHome');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('dialog-positive'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    expect(edited, 'MyHome');
  });

  testWidgets('a test picks a security mode by identifiers', (tester) async {
    final semantics = tester.ensureSemantics();
    WifiSecurityType? selected;
    await pumpView(tester, onSecurityTypeChanged: (value) => selected = value);

    await tester.tap(find.bySemanticsIdentifier('wifi-simple-security-mode'));
    await tester.pumpAndSettle();
    await tester.tap(
        find.bySemanticsIdentifier('wifi-security-mode-item-wpa3-personal'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('wifi-security-mode-ok'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(selected, WifiSecurityType.wpa3Personal);
  });
}
