import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_install_result.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_update_phase.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_update_state.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_banks_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_update_notifier.dart';
import 'package:privacy_gui/page/firmware_update/views/firmware_update_view.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';

import '../../golden_test/golden_framework/mocks/mock_firmware_update.dart';
import '../../golden_test/page/firmware_update/fixtures/firmware_update_test_data.dart';
import '../../mocks/provider_overrides/mock_common.dart';

/// The manual page's half of #1997: one call per confirm, and a dialog that
/// follows the phase.
///
/// The page used to run the install itself — upload, dispatch, a 60 s refusal
/// window, the recovery dialog, the connection-state read, `verify()` — and each
/// step stopped it a different way. The notifier runs all of that now and pins it
/// in `firmware_update_notifier_test.dart`; what is left to the page, and pinned
/// here, is the confirm, the one call, the snack bar for what no card can say, and
/// the recovery dialog when the phase says the router is rebooting.
void main() {
  late AppLocalizations loc;

  setUpAll(() async {
    loc = await AppLocalizations.delegate.load(const Locale('en'));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/package_info'),
      (MethodCall methodCall) async {
        if (methodCall.method == 'getAll') {
          return <String, dynamic>{
            'appName': 'PrivacyGUI',
            'packageName': 'com.linksys.privacygui',
            'version': '0.0.0',
            'buildNumber': '0',
          };
        }
        return null;
      },
    );
  });

  Future<void> pump(
    WidgetTester tester,
    _RecordingNotifier notifier, {
    List<Override> extra = const [],
  }) async {
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        LinksysRoute(
          path: '/',
          name: 'test_root',
          builder: (context, state) => const FirmwareUpdateView(),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...commonOverrides(),
        firmwareUpdateNotifierProvider.overrideWith(() => notifier),
        firmwareBanksDataProvider
            .overrideWith(() => FixedFirmwareBanksDataNotifier(testBanksData)),
        systemInfoDataProvider.overrideWith(
            () => FixedSystemInfoDataNotifier(testSystemInfoData)),
        ...extra,
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeJsonConfig.defaultConfig().createLightTheme(),
        routerConfig: router,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Tap Update and confirm it.
  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.text(loc.updateFirmware));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text(loc.update));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('confirming runs the whole install, once', (tester) async {
    final notifier = _RecordingNotifier(idleFileSelectedState);
    await pump(tester, notifier);

    await confirm(tester);

    expect(notifier.runs, 1,
        reason: 'one call to the end — the page no longer sequences the steps');
    expect(notifier.commandKey, matches(RegExp(r'^\d+$')),
        reason:
            'the router rejects a non-numeric commandKey during chunkedPush');
  });

  testWidgets('a reboot puts the shared recovery dialog up', (tester) async {
    final notifier = _RecordingNotifier(idleFileSelectedState,
        publishes: FirmwareUpdatePhase.rebooting);
    await pump(tester, notifier, extra: recoveryDialogOverrides());

    await confirm(tester);

    expect(find.text(loc.routerIsRebooting), findsOneWidget);

    // Popped by hand so the dialog's one-second ticker is disposed before the test
    // ends; in the app the recovery framework pops it on `authenticated`.
    Navigator.of(tester.element(find.text(loc.routerIsRebooting)),
            rootNavigator: true)
        .pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('no reboot, no dialog', (tester) async {
    // A busy router, or an image the router refused inside the window: the card
    // says so, and nothing is restarting.
    final notifier = _RecordingNotifier(idleFileSelectedState,
        publishes: FirmwareUpdatePhase.failed);
    await pump(tester, notifier);

    await confirm(tester);

    expect(find.text(loc.routerIsRebooting), findsNothing);
  });

  testWidgets('a refusal is said out loud, because no card will say it',
      (tester) async {
    // #1496. `OperationGuard.enforce` throws above the phase change, so the page
    // stays in `idle` — without the snack bar the button would appear to do
    // nothing at all.
    final notifier = _RecordingNotifier(idleFileSelectedState,
        throws: const UnauthorizedError());
    await pump(tester, notifier);

    await confirm(tester);

    expect(find.text(loc.errorUnauthorized), findsOneWidget);
  });
}

/// Stands in for the notifier's manual run, and publishes [publishes] if given —
/// the phase is all the page reads back.
class _RecordingNotifier extends FixedFirmwareUpdateNotifier {
  _RecordingNotifier(FirmwareUpdateState state, {this.publishes, this.throws})
      : super(state);

  final FirmwareUpdatePhase? publishes;
  final Object? throws;
  int runs = 0;
  String? commandKey;

  @override
  Future<FirmwareInstallResult> runManualInstall({
    required String commandKey,
  }) async {
    runs++;
    this.commandKey = commandKey;
    final error = throws;
    if (error != null) throw error;
    final phase = publishes;
    if (phase != null) state = state.copyWith(phase: phase);
    return const FirmwareInstallResult(
        verdict: FirmwareInstallVerdict.abandoned);
  }
}
