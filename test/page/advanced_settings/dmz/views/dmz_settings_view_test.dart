import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/dmz_settings.dart';
import 'package:privacy_gui/page/advanced_settings/dmz/providers/dmz_settings_provider.dart';
import 'package:privacy_gui/page/advanced_settings/dmz/providers/dmz_settings_state.dart';
import 'package:privacy_gui/page/advanced_settings/dmz/views/dmz_settings_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/dmz_setting_notifier_mocks.dart';

/// A source range and a destination IP address.
const _byRange = DMZSettingsState(
  settings: DMZSettings(
    isDMZEnabled: true,
    sourceRestriction: DMZSourceRestriction(
        firstIPAddress: '192.168.1.100', lastIPAddress: '192.168.1.150'),
    destinationIPAddress: '192.168.1.144',
  ),
  sourceType: DMZSourceType.range,
  destinationType: DMZDestinationType.ip,
);

/// Any source and a destination MAC address.
const _byMac = DMZSettingsState(
  settings: DMZSettings(
    isDMZEnabled: true,
    destinationMACAddress: 'AA:BB:CC:DD:EE:FF',
  ),
  sourceType: DMZSourceType.auto,
  destinationType: DMZDestinationType.mac,
);

List<String> _octets(String id) => [for (var i = 0; i < 4; i++) '$id-octet-$i'];

/// What the page shows in either state.
const _alwaysIds = [
  'dmz-enabled',
  'dmz-source',
  'dmz-source-item-auto',
  'dmz-source-item-range',
  'dmz-dest-type',
  'dmz-dest-type-item-ip',
  'dmz-dest-type-item-mac',
  'dmz-select-device',
  'page-save',
];

final _rangeIds = [
  ..._octets('dmz-source-range-start'),
  ..._octets('dmz-source-range-end'),
];

final _destIpIds = _octets('dmz-dest-ip');

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late MockDMZSettingNotifier mockNotifier;

  mockDependencyRegister();

  setUp(() {
    mockNotifier = MockDMZSettingNotifier();
    when(mockNotifier.subnetMask).thenReturn('255.255.255.0');
    when(mockNotifier.ipAddress).thenReturn('192.168.1.1');
  });

  Future<void> pumpPage(WidgetTester tester, DMZSettingsState state) async {
    when(mockNotifier.build()).thenReturn(state);
    when(mockNotifier.fetch(any)).thenAnswer((_) async => state);
    await tester.pumpWidget(testableSingleRoute(
      child: const DMZSettingsView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [dmzSettingsProvider.overrideWith(() => mockNotifier)],
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a source range and a destination IP address have their fields',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, _byRange);

    final found = identifierCounts(
        [..._alwaysIds, ..._rangeIds, ..._destIpIds, 'dmz-dest-mac']);
    await tester.tap(find.bySemanticsIdentifier('dmz-enabled'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {
      for (final id in [..._alwaysIds, ..._rangeIds, ..._destIpIds]) id: 1,
      'dmz-dest-mac': 0,
    });
    final saved = verify(mockNotifier.setSettings(captureAny)).captured.single
        as DMZSettings;
    expect(saved.isDMZEnabled, isFalse);
  });

  testWidgets('a test picks the source and the destination type by their keys',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, _byMac);

    final found = identifierCounts(
        [..._alwaysIds, ..._rangeIds, ..._destIpIds, 'dmz-dest-mac']);
    await tester.tap(find.bySemanticsIdentifier('dmz-source-item-range'));
    await tester.pumpAndSettle();
    // The bottom bar covers it in an 800x600 window.
    await tester
        .ensureVisible(find.bySemanticsIdentifier('dmz-dest-type-item-ip'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('dmz-dest-type-item-ip'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(found, {
      for (final id in _alwaysIds) id: 1,
      for (final id in [..._rangeIds, ..._destIpIds]) id: 0,
      'dmz-dest-mac': 1,
    });
    verify(mockNotifier.setSourceType(DMZSourceType.range)).called(1);
    verify(mockNotifier.setDestinationType(DMZDestinationType.ip)).called(1);
  });
}
