import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_item.dart';
import 'package:privacy_gui/page/wifi_settings/views/widgets/wifi_setting_modal_mixin.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';

/// Opens the mixin's modals, as a band's card does.
class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with WifiSettingModalMixin {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

// E2E tests locate the modals' controls by these (constitution 11.2, 11.3).
// One modal is open at a time, so each identifier is fixed; a list's items
// are keyed by the value the router sends.
void main() {
  mockDependencyRegister();

  Future<_HostState> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(testableSingleRoute(
      child: const _Host(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();
    return tester.state<_HostState>(find.byType(_Host));
  }

  group('the name modal', () {
    testWidgets('a test types a name and saves it by identifiers',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final host = await pumpHost(tester);
      String? edited;

      host.showWiFiNameModal('Old', (value) => edited = value);
      await tester.pumpAndSettle();
      final found = identifierCounts(
          ['wifi-ssid-name-input', 'dialog-negative', 'dialog-positive']);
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
  });

  group('the password modal', () {
    testWidgets('a test types a password and saves it by identifiers',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final host = await pumpHost(tester);
      String? edited;

      host.showWifiPasswordModal('OldPassword1', (value) => edited = value);
      await tester.pumpAndSettle();
      final found = identifierCounts([
        'wifi-password-input',
        'wifi-password-input-visibility',
        'dialog-negative',
        'dialog-positive',
      ]);
      await tester.enterText(
          find.bySemanticsIdentifier('wifi-password-input'), 'NewPassword1');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('dialog-positive'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      expect(edited, 'NewPassword1');
    });
  });

  group('the security mode modal', () {
    const ids = [
      'wifi-security-mode',
      'wifi-security-mode-item-wpa2-personal',
      'wifi-security-mode-item-wpa2-wpa3-mixed-personal',
      'wifi-security-mode-item-enhanced-open-none',
      'wifi-security-mode-cancel',
      'wifi-security-mode-ok',
    ];

    void open(_HostState host, void Function(WifiSecurityType) onSelected) =>
        host.showSecurityModeModal(
          WifiSecurityType.wpa2Or3MixedPersonal,
          const [
            WifiSecurityType.wpa2Personal,
            WifiSecurityType.wpa2Or3MixedPersonal,
            WifiSecurityType.enhancedOpenNone,
          ],
          onSelected,
        );

    testWidgets('a test picks a mode by identifiers', (tester) async {
      final semantics = tester.ensureSemantics();
      final host = await pumpHost(tester);
      WifiSecurityType? selected;

      open(host, (value) => selected = value);
      await tester.pumpAndSettle();
      final found = identifierCounts(ids);
      await tester.tap(
          find.bySemanticsIdentifier('wifi-security-mode-item-wpa2-personal'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('wifi-security-mode-ok'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      expect(selected, WifiSecurityType.wpa2Personal);
    });

    testWidgets('cancel closes it with no mode', (tester) async {
      final semantics = tester.ensureSemantics();
      final host = await pumpHost(tester);
      WifiSecurityType? selected;

      open(host, (value) => selected = value);
      await tester.pumpAndSettle();
      await tester.tap(
          find.bySemanticsIdentifier('wifi-security-mode-item-wpa2-personal'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('wifi-security-mode-cancel'));
      await tester.pumpAndSettle();
      final left = identifierCounts(ids);
      semantics.dispose();

      expect(left.values, everyElement(0), reason: '$left');
      expect(selected, isNull);
    });
  });

  group('the WiFi mode modal', () {
    testWidgets('a test picks a mode by identifiers', (tester) async {
      final semantics = tester.ensureSemantics();
      final host = await pumpHost(tester);
      WifiWirelessMode? selected;

      host.showWirelessWiFiModeModal(
        WifiWirelessMode.mixed,
        WifiWirelessMode.mixed,
        const [WifiWirelessMode.bgn, WifiWirelessMode.mixed],
        const [WifiWirelessMode.bgn, WifiWirelessMode.mixed],
        (value) => selected = value,
      );
      await tester.pumpAndSettle();
      final found = identifierCounts([
        'wifi-mode',
        'wifi-mode-item-802-11bgn',
        'wifi-mode-item-802-11mixed',
        'wifi-mode-cancel',
        'wifi-mode-ok',
      ]);
      await tester.tap(find.bySemanticsIdentifier('wifi-mode-item-802-11bgn'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('wifi-mode-ok'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      expect(selected, WifiWirelessMode.bgn);
    });
  });

  group('the channel modal', () {
    // A channel is keyed by its number; 0 is Auto.
    testWidgets('a test picks a channel by identifiers', (tester) async {
      final semantics = tester.ensureSemantics();
      final host = await pumpHost(tester);
      int? selected;

      host.showChannelModal(
        0,
        const [0, 1, 6, 11],
        WifiRadioBand.radio_24,
        (value) => selected = value,
      );
      await tester.pumpAndSettle();
      final found = identifierCounts([
        'wifi-channel',
        'wifi-channel-item-0',
        'wifi-channel-item-1',
        'wifi-channel-item-6',
        'wifi-channel-item-11',
        'wifi-channel-cancel',
        'wifi-channel-ok',
      ]);
      await tester.tap(find.bySemanticsIdentifier('wifi-channel-item-6'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('wifi-channel-ok'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      expect(selected, 6);
    });
  });

  group('the channel width modal', () {
    testWidgets('a test picks a width by identifiers', (tester) async {
      final semantics = tester.ensureSemantics();
      final host = await pumpHost(tester);
      WifiChannelWidth? selected;

      host.showChannelWidthModal(
        WifiChannelWidth.auto,
        const [WifiChannelWidth.auto, WifiChannelWidth.wide20],
        const [WifiChannelWidth.auto, WifiChannelWidth.wide20],
        (value) => selected = value,
      );
      await tester.pumpAndSettle();
      final found = identifierCounts([
        'wifi-channel-width',
        'wifi-channel-width-item-auto',
        'wifi-channel-width-item-standard',
        'wifi-channel-width-cancel',
        'wifi-channel-width-ok',
      ]);
      await tester
          .tap(find.bySemanticsIdentifier('wifi-channel-width-item-standard'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('wifi-channel-width-ok'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      expect(selected, WifiChannelWidth.wide20);
    });
  });
}
