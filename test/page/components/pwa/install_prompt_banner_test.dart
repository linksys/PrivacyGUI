import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/pwa/pwa_install_service.dart';
import 'package:privacy_gui/page/components/pwa/install_prompt_banner.dart';
import 'package:privacy_gui/page/components/pwa/ios_install_instruction_sheet.dart';
import 'package:privacy_gui/page/components/pwa/mac_safari_install_instruction_sheet.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../common/config.dart'; // Added for responsiveMobileScreens
import '../../../constitution/semantics_identifier.dart';

// Fake Service for testing
class FakePwaInstallService extends Notifier<PwaMode>
    implements PwaInstallService {
  final PwaMode initialMode;

  FakePwaInstallService(this.initialMode);

  @override
  PwaMode build() => initialMode;

  @override
  Future<void> dismiss() async {}

  @override
  Future<void> promptInstall() async {}

  @override
  bool get isIOS => initialMode == PwaMode.ios;

  @override
  bool get isMacSafari => initialMode == PwaMode.mac;

  @override
  bool get isStandalone => false;

  @override
  Future<bool> isDismissedRecently() async => false;
}

void main() {
  group('InstallPromptBanner Golden Tests', () {
    // 1. Native Install Mode (Android/Chrome)
    testLocalizations(
      'install_prompt_banner_native',
      (tester, locale) async {
        await tester.pumpWidget(
          testableSingleRoute(
            child: const Scaffold(
              body: Column(
                children: [
                  InstallPromptBanner(),
                ],
              ),
            ),
            locale: locale,
            overrides: [
              pwaInstallServiceProvider
                  .overrideWith(() => FakePwaInstallService(PwaMode.native)),
            ],
          ),
        );
        await tester.pump();
        await tester.pump();
      },
      screens: [
        responsiveMobileScreens.first,
      ],
      onCompleted: (tester) async {},
    );

    // 2. iOS Mode
    testLocalizations(
      'install_prompt_banner_ios',
      (tester, locale) async {
        await tester.pumpWidget(
          testableSingleRoute(
            child: const Scaffold(
              body: Column(
                children: [
                  InstallPromptBanner(),
                ],
              ),
            ),
            locale: locale,
            overrides: [
              pwaInstallServiceProvider
                  .overrideWith(() => FakePwaInstallService(PwaMode.ios)),
            ],
          ),
        );
        await tester.pump();
        await tester.pump();

        // Tap verify iOS sheet
        await tester.tap(find.byKey(const Key('pwa_install_button')).first);

        // Explicitly pump frames to allow bottom sheet animation to run
        for (int i = 0; i < 5; i++) {
          await tester.pump();
        }

        expect(find.byType(IosInstallInstructionSheet), findsOneWidget);
      },
      screens: [
        responsiveMobileScreens.first,
      ],
      onCompleted: (tester) async {},
    );

    // 3. MacOS Mode
    testLocalizations(
      'install_prompt_banner_mac',
      (tester, locale) async {
        await tester.pumpWidget(
          testableSingleRoute(
            child: const Scaffold(
              body: Column(
                children: [
                  InstallPromptBanner(),
                ],
              ),
            ),
            locale: locale,
            overrides: [
              pwaInstallServiceProvider
                  .overrideWith(() => FakePwaInstallService(PwaMode.mac)),
            ],
          ),
        );
        await tester.pump();
        await tester.pump();

        // Tap verify Mac sheet
        await tester.tap(find.byKey(const Key('pwa_install_button')).first);

        // Explicitly pump frames to allow bottom sheet animation to run
        for (int i = 0; i < 5; i++) {
          await tester.pump();
        }

        expect(find.byType(MacSafariInstallInstructionSheet), findsOneWidget);
      },
      screens: [
        // Use desktop size for Mac test
        responsiveDesktopScreens.first,
      ],
      onCompleted: (tester) async {},
    );
  });

  group('InstallPromptBanner label', () {
    // The button's text style replaces the theme's, so a style with no font
    // family leaves the label to the web engine's fallback font, which the web
    // build did not ship: the label drew blank (#1975).
    testWidgets('the install button keeps the theme\'s label font',
        (tester) async {
      await tester.pumpWidget(
        testableSingleRoute(
          child: const Scaffold(
            body: Column(children: [InstallPromptBanner()]),
          ),
          overrides: [
            pwaInstallServiceProvider
                .overrideWith(() => FakePwaInstallService(PwaMode.native)),
          ],
        ),
      );
      await tester.pump();

      final button = find.byKey(const Key('pwa_install_button'));
      final label =
          find.descendant(of: button, matching: find.byType(RichText));
      final style = tester.widget<RichText>(label).text.style;
      final themeFont =
          Theme.of(tester.element(button)).textTheme.labelMedium?.fontFamily;

      expect(themeFont, isNotNull);
      expect(style?.fontFamily, themeFont);
      expect(style?.fontWeight, FontWeight.bold);
    });
  });

  // Every page shows the banner, so it names its own controls (issue #1937,
  // Rules), and E2E tests install or dismiss through them (constitution 11.2).
  group('InstallPromptBanner identifiers', () {
    Future<void> pumpBanner(WidgetTester tester, PwaMode mode) async {
      await tester.pumpWidget(
        testableSingleRoute(
          locale: const Locale('en'),
          child: const Scaffold(
            body: Column(children: [InstallPromptBanner()]),
          ),
          overrides: [
            pwaInstallServiceProvider
                .overrideWith(() => FakePwaInstallService(mode)),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the banner is pwa-install-start and pwa-install-dismiss',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpBanner(tester, PwaMode.native);
      final found = {
        for (final id in ['pwa-install-start', 'pwa-install-dismiss'])
          id: identifierProblem(tester, id),
      };
      semantics.dispose();

      expect(found, {'pwa-install-start': null, 'pwa-install-dismiss': null});
    });

    for (final (mode, close) in [
      (PwaMode.ios, 'pwa-install-ios-close'),
      (PwaMode.mac, 'pwa-install-mac-close'),
    ]) {
      testWidgets('${mode.name}: the instructions close by $close',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpBanner(tester, mode);
        await tester.tap(find.bySemanticsIdentifier('pwa-install-start'));
        await tester.pumpAndSettle();
        final problem = identifierProblem(tester, close);
        await tester.tap(find.bySemanticsIdentifier(close));
        await tester.pumpAndSettle();
        final sheets = find.byType(BottomSheet).evaluate().length;
        semantics.dispose();

        expect(problem, isNull);
        expect(sheets, 0);
      });
    }
  });
}
