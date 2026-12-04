// ignore_for_file: invalid_use_of_protected_member

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/actions/better_action.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/core/jnap/models/device_info.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_provider.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_step_state.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/model/impl/personal_wifi_step.dart';
import 'package:privacy_gui/page/instant_setup/model/pnp_step.dart';
import 'package:privacy_gui/page/instant_setup/pnp_setup_view.dart';
import 'package:privacy_gui/page/instant_setup/widgets/wifi_password_widget.dart';
import 'package:privacy_gui/page/instant_setup/widgets/wifi_ssid_widget.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_warning_card.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/card/card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../common/di.dart';
import '../../common/router_boundary.dart';
import '../../common/semantics_identifiers.dart';
import '../../common/testable_router.dart';
import '../../common/theme_data.dart';
import '../../mocks/pnp_notifier_mocks.dart' as mock;
import '../../test_data/device_info_test_data.dart';
import 'data/pnp_router_data.dart';
import 'model/impl/pnp_setup_harness.dart';

void main() async {
  late mock.MockPnpNotifier mockPnpNotifier;
  mockDependencyRegister();
  ServiceHelper mockServiceHelper = getIt.get<ServiceHelper>();

  setUp(() {
    mockPnpNotifier = mock.MockPnpNotifier();
    when(mockServiceHelper.isSupportGuestNetwork(any)).thenReturn(true);
    when(mockServiceHelper.isSupportLedMode(any)).thenReturn(true);
    when(mockPnpNotifier.build()).thenReturn(PnpState(
        deviceInfo:
            NodeDeviceInfo.fromJson(jsonDecode(testDeviceInfo)['output']),
        isUnconfigured: false,
        isPrePaired: true,
        stepStateList: const {
          0: PnpStepState(status: StepViewStatus.data, data: {}),
          1: PnpStepState(status: StepViewStatus.data, data: {}),
          2: PnpStepState(status: StepViewStatus.data, data: {}),
        }));
    when(mockPnpNotifier.fetchData()).thenAnswer((_) async {
      await Future.delayed(const Duration(seconds: 5));
    });
    when(mockPnpNotifier.getDefaultWiFiSettings()).thenReturn(
      const PnpWiFiSettings(
        isSplitMode: false,
        radios: [
          PnpWiFiRadio(
            radioId: 'RADIO_2.4GHz',
            band: 'RADIO_2.4GHz',
            ssid: 'Linksys1234567',
            password: 'TestWiFiPwd12@',
            security: 'WPA2/WPA3-Mixed-Personal',
            isEnabled: true,
          ),
        ],
      ),
    );
    when(mockPnpNotifier.getDefaultGuestWiFiNameAndPassPhrase()).thenReturn((
      name: 'Guest-Linksys1234567',
      password: 'GuestTestWiFiPwd12@',
    ));
  });

  // Pumps the setup flow at [size] until the personalization step shows.
  Future<void> pumpPersonalizeStep(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.reset);
    await loadTestFonts();

    await tester.pumpWidget(
      testableSingleRoute(
        child: const PnpSetupView(),
        config: LinksysRouteConfig(
            column: ColumnGrid(column: 6, centered: true), noNaviRail: true),
        locale: const Locale('en'),
        overrides: [pnpProvider.overrideWith(() => mockPnpNotifier)],
      ),
    );
    await tester.pump(const Duration(seconds: 6));
    // Trick - setState to trigger build
    tester
        .state<ConsumerState<PnpSetupView>>(find.byType(PnpSetupView))
        .setState(() {});
    await tester.pumpAndSettle();
  }

  final ssidField = find.descendant(
    of: find.byType(WiFiSSIDField),
    matching: find.byType(TextField),
  );
  final optionalNotice =
      find.textContaining('Personalizing your WiFi is optional');
  final reminder = find.textContaining('Keep in mind');
  final warning = find.textContaining('will stop the QR codes');
  final warningCard = find.byType(WiFiQRWarningCard);
  // The whole card a band's fields sit in, not just its title inside the
  // card's padding.
  final firstBandCard = find
      .ancestor(of: find.text('2.4 GHz'), matching: find.byType(AppCard))
      .first;

  // Read top to bottom: [above] ends before [below] starts.
  void expectAbove(WidgetTester tester, Finder above, Finder below) {
    expect(
      tester.getBottomLeft(above).dy,
      lessThanOrEqualTo(tester.getTopLeft(below).dy),
    );
  }

  // The defaults info modal holds six paragraphs, so it cannot be a plain
  // Column: on a short viewport, or in a locale with longer copy, the body
  // must scroll instead of overflowing.
  testWidgets('defaults info modal body scrolls instead of overflowing',
      (tester) async {
    // 420px tall leaves the six paragraphs no chance of fitting - an
    // unscrollable body fails here with a RenderFlex overflow.
    await pumpPersonalizeStep(tester, const Size(1280, 420));

    final helpButton = find.byIcon(LinksysIcons.help);
    await tester.ensureVisible(helpButton);
    await tester.pumpAndSettle();
    await tester.tap(helpButton);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    final scrollable = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(Scrollable),
    );
    expect(scrollable, findsOneWidget);

    // The title and the Close action sit outside the scroll view, so they stay
    // reachable no matter how long the body gets.
    expect(find.text('Personalize your WiFi name and password'), findsWidgets);
    expect(find.textContaining('Close'), findsWidgets);

    // The last paragraph starts off-screen and scrolling reaches it.
    final lastParagraph = find.textContaining('factory reset your router');
    await tester.scrollUntilVisible(lastParagraph, 300, scrollable: scrollable);
    await tester.pumpAndSettle();
    expect(lastParagraph, findsOneWidget);
  });

  // Between the optional notice and the fields, the reminder - and the warning
  // that replaces it - is read before the user starts typing, not found under
  // the password afterwards.
  testWidgets('the reminder and the QR warning sit above the WiFi name field',
      (tester) async {
    await pumpPersonalizeStep(tester, const Size(1280, 1200));

    expectAbove(tester, optionalNotice, reminder);
    expectAbove(tester, reminder, find.byType(WiFiSSIDField));

    await tester.enterText(ssidField, 'MyHomeWiFi');
    await tester.pumpAndSettle();
    expectAbove(tester, optionalNotice, warningCard);
    expectAbove(tester, warningCard, find.byType(WiFiSSIDField));
  });

  // With per-band names, the fields sit in one card per band - the reminder,
  // and the warning that replaces it, still come before the first of them.
  testWidgets(
      'with split bands the reminder and the QR warning sit above the first band',
      (tester) async {
    when(mockPnpNotifier.getDefaultWiFiSettings()).thenReturn(
      const PnpWiFiSettings(
        isSplitMode: true,
        radios: [
          PnpWiFiRadio(
            radioId: 'RADIO_2.4GHz',
            band: 'RADIO_2.4GHz',
            ssid: 'Linksys1234567',
            password: 'TestWiFiPwd12@',
            security: 'WPA2/WPA3-Mixed-Personal',
            isEnabled: true,
          ),
          PnpWiFiRadio(
            radioId: 'RADIO_5GHz',
            band: 'RADIO_5GHz',
            ssid: 'Linksys1234567_5GHz',
            password: 'TestWiFiPwd12@',
            security: 'WPA2/WPA3-Mixed-Personal',
            isEnabled: true,
          ),
        ],
      ),
    );
    await pumpPersonalizeStep(tester, const Size(1280, 1600));

    expectAbove(tester, optionalNotice, reminder);
    expectAbove(tester, reminder, firstBandCard);

    await tester.enterText(ssidField.first, 'MyHomeWiFi');
    await tester.pumpAndSettle();
    expectAbove(tester, optionalNotice, warningCard);
    expectAbove(tester, warningCard, firstBandCard);
  });

  // The QR warning must track the fields, not the visit: keeping the shipped
  // credentials changes nothing, so warning about the printed QR codes would be
  // wrong until something is actually edited.
  testWidgets('QR warning follows edits to the shipped WiFi credentials',
      (tester) async {
    await pumpPersonalizeStep(tester, const Size(1280, 1200));

    // Untouched defaults - plain reminder only.
    expect(reminder, findsOneWidget);
    expect(warning, findsNothing);

    await tester.enterText(ssidField, 'MyHomeWiFi');
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);
    expect(reminder, findsNothing);

    // Typing the shipped SSID back takes the warning away again.
    await tester.enterText(ssidField, 'Linksys1234567');
    await tester.pumpAndSettle();
    expect(warning, findsNothing);
    expect(reminder, findsOneWidget);
  });

  // A screen reader announces the button as the help icon it shows, both on
  // the reminder and on the warning card that replaces it.
  testWidgets('the explain button is announced as help', (tester) async {
    await pumpPersonalizeStep(tester, const Size(1280, 1200));
    expect(find.bySemanticsLabel('help'), findsOneWidget);

    await tester.enterText(ssidField, 'MyHomeWiFi');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('help'), findsOneWidget);
  });

  // The warning is about the printed QR codes, so its help button explains
  // those - in the same words WiFi Settings uses for the same warning.
  testWidgets('the QR warning explains the printed QR codes', (tester) async {
    await pumpPersonalizeStep(tester, const Size(1280, 1200));

    await tester.enterText(ssidField, 'MyHomeWiFi');
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(WiFiQRWarningCard),
      matching: find.byIcon(LinksysIcons.help),
    ));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('About the printed QR codes'),
      ),
      findsOneWidget,
    );
  });

  group('pnpWiFiRadioIdentifierKey', () {
    // The key WiFi Settings gives the radio's QR card (issue #1945).
    test('is the radio\'s band, as WiFi Settings keys it', () {
      expect(pnpWiFiRadioIdentifierKey('RADIO_2.4GHz'), '2-4ghz');
      expect(pnpWiFiRadioIdentifierKey('RADIO_5GHz'), '5ghz');
      expect(pnpWiFiRadioIdentifierKey('RADIO_6GHz'), '6ghz');
    });

    test('tells a tri-band router\'s two 5 GHz radios apart', () {
      expect(pnpWiFiRadioIdentifierKey('RADIO_5GHz'), '5ghz');
      expect(pnpWiFiRadioIdentifierKey('RADIO_5GHz_2'), '5ghz-2');
    });
  });

  // E2E tests locate the step's controls by these (constitution 11.2, 11.3).
  group('identifiers', () {
    // A tri-band router, as getDefaultWiFiSettings reads it: the band is
    // JNAP's, so both 5 GHz radios report `5GHz`.
    const splitBands = PnpWiFiSettings(
      isSplitMode: true,
      radios: [
        PnpWiFiRadio(
          radioId: 'RADIO_2.4GHz',
          band: '2.4GHz',
          ssid: 'Linksys1234567',
          password: 'TestWiFiPwd12@',
          security: 'WPA2/WPA3-Mixed-Personal',
          isEnabled: true,
        ),
        PnpWiFiRadio(
          radioId: 'RADIO_5GHz',
          band: '5GHz',
          ssid: 'Linksys1234567_5GHz',
          password: 'TestWiFiPwd12@',
          security: 'WPA2/WPA3-Mixed-Personal',
          isEnabled: true,
        ),
        PnpWiFiRadio(
          radioId: 'RADIO_5GHz_2',
          band: '5GHz',
          ssid: 'Linksys1234567_5GHz_2',
          password: 'TestWiFiPwd12@',
          security: 'WPA2/WPA3-Mixed-Personal',
          isEnabled: true,
        ),
      ],
    );
    const allIds = ['pnp-wifi-ssid-all', 'pnp-wifi-password-all'];
    const bandIds = [
      'pnp-wifi-ssid-2-4ghz',
      'pnp-wifi-password-2-4ghz',
      'pnp-wifi-ssid-5ghz',
      'pnp-wifi-password-5ghz',
      'pnp-wifi-ssid-5ghz-2',
      'pnp-wifi-password-5ghz-2',
    ];

    testWidgets('one network has one name and one password', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPersonalizeStep(tester, const Size(1280, 1200));

      final found = identifierCounts([
        ...allIds,
        ...bandIds,
        'pnp-wifi-help',
        'pnp-step-back',
        'pnp-step-next',
      ]);
      semantics.dispose();

      expect(found, {
        for (final id in allIds) id: 1,
        for (final id in bandIds) id: 0,
        'pnp-wifi-help': 1,
        'pnp-step-back': 1,
        'pnp-step-next': 1,
      });
    });

    testWidgets('split bands have a name and a password each', (tester) async {
      when(mockPnpNotifier.getDefaultWiFiSettings()).thenReturn(splitBands);
      final semantics = tester.ensureSemantics();
      await pumpPersonalizeStep(tester, const Size(1280, 2000));

      final found = identifierCounts([...allIds, ...bandIds]);
      semantics.dispose();

      expect(found, {
        for (final id in allIds) id: 0,
        for (final id in bandIds) id: 1,
      });
    });

    testWidgets('help explains the defaults, and closes', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPersonalizeStep(tester, const Size(1280, 1200));

      await tester.tap(find.bySemanticsIdentifier('pnp-wifi-help'));
      await tester.pumpAndSettle();
      final opened = identifierCounts(['pnp-wifi-info-close']);
      await tester.tap(find.bySemanticsIdentifier('pnp-wifi-info-close'));
      await tester.pumpAndSettle();
      final closed = identifierCounts(['pnp-wifi-info-close']);
      semantics.dispose();

      expect(opened, {'pnp-wifi-info-close': 1});
      expect(closed, {'pnp-wifi-info-close': 0});
    });
  });

  // What PnP saves from the step: the real PnpNotifier over a RouterBoundary,
  // on an auto-parented router with neither guest WiFi nor night mode, where
  // this step is the one that saves. The user types into the step's own
  // fields, so a change to the map the step hands PnP turns these red.
  group('what PnP saves from the step', () {
    late RouterBoundary router;

    final passwordField = find.descendant(
      of: find.byType(WiFiPasswordField),
      matching: find.byType(TextField),
    );

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      when(mockServiceHelper.isSupportGuestNetwork(any)).thenReturn(false);
      when(mockServiceHelper.isSupportLedMode(any)).thenReturn(false);
      router = RouterBoundary()
        ..refuses(JNAPAction.getAutoMasterStatus)
        ..holds(JNAPAction.getDevices, {
          'revision': 1,
          'devices': [pnpDevice('router', nodeType: 'Master')],
        });
      holdPnpReads(router,
          autoConfiguration: pnpAutoConfiguration(method: 'AutoParent'));
    });

    testWidgets('writes the name and password typed to every band',
        (tester) async {
      await openPnpSetup(tester, router: router, pnp: ArrivedPnp());

      await tester.enterText(ssidField, 'MyHome');
      await tester.enterText(passwordField, 'MyHomePass1');
      await tester.pumpAndSettle();
      await tapAndSave(tester, 'Next');

      expect(router.payloadsOf(JNAPAction.setRadioSettings).single, {
        'radios': [
          pnpSavedBand('RADIO_2.4GHz', '2.4GHz',
              ssid: 'MyHome', passphrase: 'MyHomePass1'),
          pnpSavedBand('RADIO_5GHz', '5GHz',
              ssid: 'MyHome', passphrase: 'MyHomePass1', channel: 149),
        ],
      });
    });

    testWidgets(
        'writes each band its own name and password when the router\'s bands '
        'differ', (tester) async {
      router.holds(
          JNAPAction.getRadioInfo,
          pnpRadioInfo(radios: [
            pnpRadio('RADIO_2.4GHz', '2.4GHz'),
            pnpRadio('RADIO_5GHz', '5GHz',
                ssid: 'Linksys00042-5G', channel: 149),
          ]));
      // Each band's fields by its identifier, as an E2E test finds them.
      final semantics = tester.ensureSemantics();
      await openPnpSetup(tester, router: router, pnp: ArrivedPnp());

      await tester.enterText(
          find.bySemanticsIdentifier('pnp-wifi-ssid-2-4ghz'), 'Home-2G');
      await tester.enterText(
          find.bySemanticsIdentifier('pnp-wifi-password-2-4ghz'),
          'Pass-2G-123');
      await tester.enterText(
          find.bySemanticsIdentifier('pnp-wifi-ssid-5ghz'), 'Home-5G');
      await tester.enterText(
          find.bySemanticsIdentifier('pnp-wifi-password-5ghz'), 'Pass-5G-123');
      await tester.pumpAndSettle();
      await tapIdentifierAndSave(tester, 'pnp-step-next');
      semantics.dispose();

      expect(router.payloadsOf(JNAPAction.setRadioSettings).single, {
        'radios': [
          pnpSavedBand('RADIO_2.4GHz', '2.4GHz',
              ssid: 'Home-2G', passphrase: 'Pass-2G-123'),
          pnpSavedBand('RADIO_5GHz', '5GHz',
              ssid: 'Home-5G', passphrase: 'Pass-5G-123', channel: 149),
        ],
      });
    });
  });
}
