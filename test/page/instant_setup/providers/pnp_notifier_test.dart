import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/core/session/providers/session_provider.dart';
import 'package:privacy_gui/page/_shared/models/mesh_topology_info.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_ota_check_result.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_install_result.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_update_phase.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_update_state.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_banks_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_update_notifier.dart';
import 'package:privacy_gui/framework/preservable.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_write.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_night_mode_draft_provider.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_notifier.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_providers.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_setting_steps_provider.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_wifi_draft_provider.dart';
import 'package:privacy_gui/page/instant_setup/services/pnp_service.dart';
import 'package:privacy_gui/page/instant_setup/services/pnp_status_service.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/night_mode_provider.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:privacy_gui/core/usp/services/session_restore_outcome.dart';

import '../../../mocks/provider_overrides/mock_firmware_update.dart';
import '../../../mocks/provider_overrides/mock_node_light.dart';
import '../../../mocks/test_data/devices_test_data.dart';
import '../../../mocks/test_data/node_light_test_data.dart';
import '../../../mocks/test_data/wifi_settings_test_data.dart';

class MockUspClient extends Mock implements UspClient {}

class MockPnpService extends Mock implements PnpService {}

class MockPnpStatusService extends Mock implements PnpStatusService {}

class MockSessionNotifier extends Mock implements SessionNotifier {}

/// The app-wide Wi-Fi cache, counting how often it is read from the router
/// (#1910 retest, #1511 handover note).
class _CountingWifiDataNotifier extends WifiDataNotifier {
  int builds = 0;

  @override
  Future<WifiData> build() async {
    builds++;
    return WifiSettingsTestData.createWifiData();
  }
}

/// Mountable session notifier that records [saveSelectedNetwork] calls.
///
/// A plain mocktail mock cannot be mounted by Riverpod (it lacks the internal
/// `_setElement` hook), so tests that actually invoke `sessionProvider.notifier`
/// use this spy instead of [MockSessionNotifier].
class SpySessionNotifier extends Notifier<SessionState>
    implements SessionNotifier {
  final List<({String sn, String networkId})> savedNetworks = [];

  @override
  SessionState build() => const SessionState();

  @override
  Future<void> saveSelectedNetwork(String sn, String networkId) async {
    savedNetworks.add((sn: sn, networkId: networkId));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePnpWifiWrite extends Fake implements PnpWifiWrite {}

/// Stands in for the re-login [PnpNotifier.testReconnect] does before asking the
/// router anything. The real one needs a WASM session and token storage.
class _CountingAuthCoordinator implements UspAuthCoordinator {
  int restoreCalls = 0;

  @override
  Future<SessionRestoreOutcome> restoreSession() async {
    restoreCalls++;
    return SessionRestoreOutcome.restored;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ─── Firmware stage doubles (#1553) ──────────────────────────────────────────

/// A [FirmwareUpdateNotifier] that answers instead of asking the router.
///
/// Not `FixedFirmwareUpdateNotifier` from `mock_firmware_update.dart`: that one
/// pins one state and hard-codes `abandoned` for both the check and the install,
/// which is the single outcome REQ-B1 does *not* need — every branch here is a
/// different verdict, and two of them have to throw.
class SpyFirmwareUpdateNotifier extends FirmwareUpdateNotifier {
  SpyFirmwareUpdateNotifier({
    this.checkResult = const FirmwareOtaCheckResult.noUpdateFound(),
    this.checkError,
    this.checkDelay,
    this.installResult = const FirmwareInstallResult(
      verdict: FirmwareInstallVerdict.flashing,
    ),
    this.installLeavesPhase = FirmwareUpdatePhase.installing,
    this.cancelError,
    this.readsBanksOnCheck = true,
    this.rebootTakes = Duration.zero,
  });

  final FirmwareOtaCheckResult checkResult;
  final Object? checkError;
  final Duration? checkDelay;
  final FirmwareInstallResult installResult;

  /// The phase the install leaves behind, which is what the stage's cleanup has to
  /// deal with. `installing` on the happy path; `failed` is the state the real
  /// notifier reaches on `fwup_state=5`, and the one `isUpdating` cannot see.
  final FirmwareUpdatePhase installLeavesPhase;

  /// Thrown from [cancel], to reach the cleanup path from outside the stage.
  final Object? cancelError;
  final bool readsBanksOnCheck;

  /// How long the run's reboot wait takes here, bounded by the deadline PnP
  /// passes. The wait itself is the firmware notifier's since #1997 — entering
  /// recovery, the deadline, a recovery that declines — and is pinned in
  /// `firmware_update_notifier_test.dart`; this stands in for its duration, so a
  /// stage that did not await the run is still told apart from one that did.
  final Duration rebootTakes;

  int checkCalls = 0;
  int reboots = 0;
  int cancelCalls = 0;
  final List<int> installedOtaInstances = [];

  /// What PnP asked the run for.
  Duration? rebootDeadline;
  bool? verifyAfterReboot;

  @override
  FirmwareUpdateState build() => const FirmwareUpdateState();

  @override
  Future<void> loadBanks({bool refresh = false}) async {}

  @override
  Future<FirmwareOtaCheckResult> checkForUpdate() async {
    checkCalls++;
    // The real method awaits the L1 banks future before it answers anything, and
    // `_runFirmwareStage` reads that same provider *synchronously* afterwards. A
    // spy that skipped the await would leave it `AsyncLoading` and so test an
    // ordering production never has.
    if (readsBanksOnCheck) await ref.read(firmwareBanksDataProvider.future);
    if (checkDelay != null) await Future<void>.delayed(checkDelay!);
    if (checkError != null) throw checkError!;
    return checkResult;
  }

  /// The firmware page's OTA run (#1997), which PnP calls instead of a sequence
  /// of its steps.
  @override
  Future<FirmwareInstallResult> runOtaInstall({
    required int otaInstance,
    Duration? rebootDeadline,
    bool verifyAfterReboot = true,
  }) async {
    installedOtaInstances.add(otaInstance);
    this.rebootDeadline = rebootDeadline;
    this.verifyAfterReboot = verifyAfterReboot;
    // The real run leaves the phase set, which is what the stage's `finally` has
    // to undo — pinned by [cancelCalls].
    state = state.copyWith(phase: installLeavesPhase);
    if (installResult.isFlashing) {
      reboots++;
      final deadline = rebootDeadline;
      await Future<void>.delayed(
          deadline != null && deadline < rebootTakes ? deadline : rebootTakes);
    }
    return installResult;
  }

  @override
  void cancel() {
    cancelCalls++;
    if (cancelError != null) throw cancelError!;
    super.cancel();
  }
}

/// The connection state, settable, without the real notifier's `build`.
///
/// [AppConnectionStateNotifier.build] wires an SSE manager and two listeners, so
/// the real one cannot be mounted in a plain `ProviderContainer` — and what the
/// firmware stage needs from it is exactly one thing: that the value it publishes
/// can be moved out of `waitingForRecovery` from the test.
class SpyAppConnectionStateNotifier extends Notifier<AppConnectionState>
    implements AppConnectionStateNotifier {
  @override
  AppConnectionState build() => AppConnectionState.authenticated;

  void publish(AppConnectionState next) => state = next;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A banks provider that read fine once and then failed, for the
/// `hasError`-before-`valueOrNull` guard.
///
/// A notifier whose `build` simply throws would **not** pin that guard: with no
/// previous value, `valueOrNull` is null anyway and the two orders agree. The
/// order only decides anything in the state `FirmwareBanksDataNotifier.refresh()`
/// actually produces — `AsyncError` with the last good value still attached —
/// which is what [failWhileKeepingValue] reproduces.
class StaleFirmwareBanksDataNotifier extends FirmwareBanksDataNotifier {
  @override
  Future<FirmwareBanksData> build() async => gateFirmwareBanksWithOta;

  void failWhileKeepingValue() {
    state = AsyncError<FirmwareBanksData>(
      const NetworkError(detail: 'banks refresh failed'),
      StackTrace.current,
    ).copyWithPrevious(state);
  }
}

/// `nightModeProvider` recording each save into [sent] and [saved], then
/// throwing [error] or what [errorFor] returns, when there is one (#1901).
class _SpyNightModeNotifier extends NightModeNotifier {
  _SpyNightModeNotifier(this.sent, {this.error, this.errorFor});

  final List<String> sent;
  final Object? error;
  final Object? Function()? errorFor;
  final List<NightModeSetting> saved = [];

  @override
  Future<void> save(NightModeSetting target) async {
    sent.add('night-mode');
    saved.add(target);
    if (error ?? errorFor?.call() case final e?) throw e;
  }
}

class _MockNodeLightService extends Mock implements UspNodeLightService {}

/// The node lights' L1 whose first read never answers (#1901).
class _SilentNodeLightData extends NodeLightDataNotifier {
  @override
  Future<NodeLightsUIModel> build() => Completer<NodeLightsUIModel>().future;
}

/// The Night Mode draft with a bug in [markAsSaved] (#1901).
class _DraftThatFailsToMarkSaved extends PnpNightModeDraftNotifier {
  @override
  void markAsSaved() => throw StateError('a bug after the write landed');
}

/// The node lights' L1 whose first read fails (#1901).
class _FailingNodeLightData extends NodeLightDataNotifier {
  @override
  Future<NodeLightsUIModel> build() async =>
      throw const NetworkError(detail: 'Device.LEDs read failed');
}

/// [container], holding the flow the way `PnpFlowShell` does in the app.
///
/// `pnpProvider` is `autoDispose` since #1511 P3, and alive only while
/// something watches it. Here nothing does, so without this a flow read with
/// `container.read` is disposed between the awaits of the transition under
/// test, and the next `state =` lands on a dead notifier.
///
/// The steps' drafts need nothing of the kind: the flow holds the ones it
/// begins (#1511 P4).
ProviderContainer _holdingTheFlow(ProviderContainer container) {
  container.listen(pnpProvider, (_, __) {});
  return container;
}

void main() {
  setUpAll(() {
    registerFallbackValue(FakePnpWifiWrite());
  });
  late MockUspClient mockUsp;
  late MockPnpService mockPnpService;
  late MockPnpStatusService mockPnpStatusService;
  late MockSessionNotifier mockSessionNotifier;

  const testFactoryResult = FactoryDefaultCheckResult(
    serialNumber: 'SN123',
    modelName: 'M60TB',
  );

  final testMain = PnpMainWifiSettings(
    ssid: 'TestSSID',
    password: 'TestPass123',
    ssidRows: [uspRowId('Device.WiFi.SSID.1.')],
    accessPointRows: [uspRowId('Device.WiFi.AccessPoint.1.')],
  );

  final testWizardData = PnpWizardData(main: testMain);

  /// Stubs an entry that finds internet and reads [router] and [nodes], so
  /// `startPostLoginFlow()` reaches the steps.
  void stubWizardEntry({
    PnpWizardData? router,
    List<NodeEntity> nodes = const [],
  }) {
    when(() => mockPnpService.checkFactoryDefault())
        .thenAnswer((_) async => testFactoryResult);
    when(() => mockPnpService.checkInternetConnected())
        .thenAnswer((_) async => true);
    when(() => mockPnpService.fetchWizardData())
        .thenAnswer((_) async => router ?? testWizardData);
    when(() => mockPnpService.fetchMeshTopology()).thenAnswer(
        (_) async => MeshTopologyInfo(nodes: nodes, clientToNodeMap: const {}));
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockUsp = MockUspClient();
    mockPnpService = MockPnpService();
    mockPnpStatusService = MockPnpStatusService();
    mockSessionNotifier = MockSessionNotifier();

    when(() => mockUsp.isAuthenticated).thenReturn(true);
  });

  ProviderContainer createContainer() {
    return _holdingTheFlow(ProviderContainer(
      overrides: [
        uspClientProvider.overrideWithValue(mockUsp),
        pnpServiceProvider.overrideWithValue(mockPnpService),
        pnpStatusServiceProvider.overrideWithValue(mockPnpStatusService),
        mutationGateProvider.overrideWithValue(MutationGate()),
        sessionProvider.overrideWith(() => mockSessionNotifier),
      ],
    ));
  }

  group('PnpNotifier — startPostLoginFlow', () {
    test('initial state is AdminCheckingInternet', () {
      final container = createContainer();

      final state = container.read(pnpProvider);

      expect(state.phase, isA<AdminCheckingInternet>());
      container.dispose();
    });

    test('successful flow transitions to WizardConfiguring', () async {
      when(() => mockPnpService.checkFactoryDefault())
          .thenAnswer((_) async => testFactoryResult);
      when(() => mockPnpService.checkInternetConnected())
          .thenAnswer((_) async => true);
      when(() => mockPnpService.fetchWizardData())
          .thenAnswer((_) async => testWizardData);
      when(() => mockPnpService.fetchMeshTopology())
          .thenAnswer((_) async => MeshTopologyInfo.empty);

      final container = createContainer();
      final notifier = container.read(pnpProvider.notifier);

      await notifier.startPostLoginFlow();
      await Future.delayed(Duration.zero);

      final state = container.read(pnpProvider);
      expect(state.phase, isA<WizardConfiguring>());
      expect(state.serialNumber, 'SN123');
      expect(state.modelName, 'M60TB');
      container.dispose();
    });

    test('no internet hands off to troubleshooting and reads nothing more',
        () async {
      // #1511 P1: the WAN prefill belongs to the troubleshooting flow, which
      // reads it itself, so PnP's entry check stops at the hand-off — one
      // question asked of the router, and the WAN settings left alone. Nor the
      // Wi-Fi name: the hand-off carries nothing, and no page read it.
      when(() => mockPnpService.checkFactoryDefault())
          .thenAnswer((_) async => testFactoryResult);
      when(() => mockPnpService.checkInternetConnected())
          .thenAnswer((_) async => false);

      final container = createContainer();
      await container.read(pnpProvider.notifier).startPostLoginFlow();

      expect(container.read(pnpProvider).phase, const NoInternet());
      verify(() => mockPnpService.checkFactoryDefault()).called(1);
      verify(() => mockPnpService.checkInternetConnected()).called(1);
      verifyNoMoreInteractions(mockPnpService);
      container.dispose();
    });

    test('device info read failure transitions to AdminReadFailure phase',
        () async {
      when(() => mockPnpService.checkFactoryDefault())
          .thenThrow(const NetworkError(detail: 'Network error'));

      final container = createContainer();
      final notifier = container.read(pnpProvider.notifier);

      await notifier.startPostLoginFlow();

      final state = container.read(pnpProvider);
      expect(state.phase, isA<AdminReadFailure>());
      expect(
          (state.phase as AdminReadFailure).detail, contains('Network error'));
      container.dispose();
    });

    // Regression for #1098: a WAN read FAILURE (USP GET returned empty →
    // WanStatus.fetch throws) must NOT collapse into NoInternet. That state is
    // reserved for the router *confirming* no internet (returns false, no throw).
    test('WAN read failure transitions to AdminReadFailure, not NoInternet',
        () async {
      when(() => mockPnpService.checkFactoryDefault())
          .thenAnswer((_) async => testFactoryResult);
      when(() => mockPnpService.checkInternetConnected())
          .thenThrow(const InvalidInputError(code: 9998, detail: 'missing'));

      final container = createContainer();
      final notifier = container.read(pnpProvider.notifier);

      await notifier.startPostLoginFlow();

      final state = container.read(pnpProvider);
      expect(state.phase, isA<AdminReadFailure>());
      expect((state.phase as AdminReadFailure).code, 9998);
      container.dispose();
    });

    test('a Wi-Fi read that fails carries its ServiceError, not its text',
        () async {
      // Constitution §13.4/§13.6: the screen localizes the error itself, so the
      // phase holds the typed error — `'$e'` reached the screen verbatim.
      stubWizardEntry();
      const failure = NetworkError(detail: 'USP GET timed out');
      when(() => mockPnpService.fetchWizardData()).thenThrow(failure);

      final container = createContainer();
      await container.read(pnpProvider.notifier).startPostLoginFlow();

      expect(
          container.read(pnpProvider).phase, const WizardError(error: failure));
      expect(container.read(pnpProvider).plan, isNull,
          reason: 'no plan, so Try again starts the entry over');
      container.dispose();
    });

    test(
        'a wizard init that fails on something not a ServiceError ends on '
        'the error screen, typed (§13.4.3)', () async {
      // A bug of ours, not the router's answer. The spinner has no button, so
      // the init must not stay on it.
      stubWizardEntry();
      final bug = StateError('a bug in building the plan');
      when(() => mockPnpService.fetchWizardData()).thenThrow(bug);

      final container = createContainer();
      await container.read(pnpProvider.notifier).startPostLoginFlow();

      final phase = container.read(pnpProvider).phase;
      expect(phase, isA<WizardError>());
      final error = (phase as WizardError).error;
      expect(error, isA<UnexpectedError>());
      expect((error as UnexpectedError).originalError, same(bug));
      container.dispose();
    });

    test(
        'an entry check that fails on something not a ServiceError ends on '
        'the read-failure card (§13.4.3)', () async {
      // The checking screen has no button.
      when(() => mockPnpService.checkFactoryDefault())
          .thenThrow(StateError('a bug in the entry check'));

      final container = createContainer();
      await container.read(pnpProvider.notifier).startPostLoginFlow();

      expect(container.read(pnpProvider).phase, const AdminReadFailure());
      container.dispose();
    });
  });

  group('PnpNotifier — the flow plan (#1511 P4)', () {
    final guest = PnpGuestWifiSettings(
      enabled: true,
      ssid: 'TestSSID-guest',
      password: 'GuestPass123',
      ssidRows: [uspRowId('Device.WiFi.SSID.3.')],
      accessPointRows: [uspRowId('Device.WiFi.AccessPoint.3.')],
    );

    Future<ProviderContainer> enterWizard(PnpWizardData router) async {
      stubWizardEntry(router: router);
      final container = createContainer();
      addTearDown(container.dispose);
      await container.read(pnpProvider.notifier).startPostLoginFlow();
      return container;
    }

    test('a router with a guest SSID gets a guest step, before Your Network',
        () async {
      final container =
          await enterWizard(PnpWizardData(main: testMain, guest: guest));

      final plan = container.read(pnpProvider).plan!;
      expect(plan.stepIds, ['wifi', 'guest', 'network']);
      expect(plan.saveStepId, 'guest',
          reason: 'Save is on the last setting step (#1511 P5)');
    });

    test('a router without one has no guest step', () async {
      final container = await enterWizard(testWizardData);

      expect(container.read(pnpProvider).plan!.stepIds, ['wifi', 'network']);
    });

    test(
        'the plan is built once: the entry running again reads nothing and '
        'changes nothing', () async {
      final container =
          await enterWizard(PnpWizardData(main: testMain, guest: guest));
      final before = container.read(pnpProvider);

      await container.read(pnpProvider.notifier).startPostLoginFlow();

      verify(() => mockPnpService.fetchWizardData()).called(1);
      expect(container.read(pnpProvider), same(before));
    });

    test('the drafts begin at what the wizard read', () async {
      final container =
          await enterWizard(PnpWizardData(main: testMain, guest: guest));

      expect(container.read(pnpMainWifiDraftProvider).current, testMain);
      expect(container.read(pnpGuestWifiDraftProvider).current, guest);
    });

    test('a draft lives as long as the flow, not as long as its page',
        () async {
      // In the app the step's page is gone as soon as the user presses Next,
      // and nothing else on screen watches its draft: the flow holding it is
      // what keeps the edit. Letting the event loop turn is what gives an
      // unwatched `autoDispose` draft the chance to be dropped.
      final container = await enterWizard(testWizardData);
      container.read(pnpMainWifiDraftProvider.notifier).setSsid('Typed');

      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(container.read(pnpMainWifiDraftProvider).current.ssid, 'Typed');
    });

    test('an edit goes to its draft and leaves the flow state alone', () async {
      // What lets a new step be added without a field here: the flow holds
      // where the user is, never what they typed.
      final container = await enterWizard(testWizardData);
      final before = container.read(pnpProvider);

      container.read(pnpMainWifiDraftProvider.notifier).setSsid('NewSSID');

      expect(container.read(pnpProvider), same(before));
      expect(container.read(pnpMainWifiDraftProvider.notifier).isDirty(), true);
    });
  });

  group('PnpNotifier — refreshMeshNodes (#1734), on Your Network (#1511 P5)',
      () {
    final controller = DevicesTestData.createMaster();
    final joined = DevicesTestData.createWifiSlave();
    final topology = MeshTopologyInfo(
      nodes: [controller, joined],
      clientToNodeMap: const {},
    );
    const ready = WizardWifiReady(ssid: 'TestSSID', password: 'TestPass123');

    /// The wizard read with the controller only, and the flow on Your
    /// Network — where it is once the save has landed (#1511 P5). The entry's
    /// own node read is forgotten, so a case counts only its re-reads.
    Future<PnpNotifier> onYourNetwork(ProviderContainer container) async {
      stubWizardEntry(nodes: [controller]);
      final notifier = container.read(pnpProvider.notifier);
      await notifier.startPostLoginFlow();
      container.read(pnpMainWifiDraftProvider.notifier).markAsSaved();
      notifier.setDemoPhase(const WizardYourNetwork(ready: ready));
      clearInteractions(mockPnpService);
      return notifier;
    }

    test('replaces the nodes, and leaves the saved Wi-Fi and the step alone',
        () async {
      final container = createContainer();
      final notifier = await onYourNetwork(container);
      when(() => mockPnpService.fetchMeshTopology())
          .thenAnswer((_) async => topology);
      final before = container.read(pnpProvider);

      await notifier.refreshMeshNodes();

      final after = container.read(pnpProvider);
      expect(after.meshNodes, [controller, joined]);
      expect(after.phase, same(before.phase));
      expect(after.plan, same(before.plan));
      expect(container.read(pnpMainWifiDraftProvider).current, testMain);
      expect(container.read(pnpWizardDraftsProvider).isDirty(), isFalse);
      container.dispose();
    });

    test('an answer that lands after Done leaves the firmware stage alone',
        () async {
      // Done is open to the user as soon as the add-nodes page pops, with the
      // re-read still out. The nodes are flow data, not part of the phase
      // (#1511 P4), so the answer cannot overwrite the phase Done moved to.
      final container = createContainer();
      final notifier = await onYourNetwork(container);
      final answer = Completer<MeshTopologyInfo>();
      when(() => mockPnpService.fetchMeshTopology())
          .thenAnswer((_) => answer.future);

      final refresh = notifier.refreshMeshNodes();
      notifier.setDemoPhase(const WizardCheckingFirmware());
      answer.complete(topology);
      await refresh;

      expect(container.read(pnpProvider).phase, isA<WizardCheckingFirmware>());
      expect(container.read(pnpProvider).meshNodes, [controller, joined]);
      container.dispose();
    });

    test('an empty answer keeps the list the step showed', () async {
      // fetchMeshTopology answers a failed read with an empty topology, and the
      // controller is always one of its own nodes: none is a read that failed.
      final container = createContainer();
      final notifier = await onYourNetwork(container);
      when(() => mockPnpService.fetchMeshTopology())
          .thenAnswer((_) async => MeshTopologyInfo.empty);

      await notifier.refreshMeshNodes();

      expect(container.read(pnpProvider).meshNodes, [controller]);
      container.dispose();
    });

    test('anywhere but Your Network the router is not asked (#1511 P5)',
        () async {
      // Nodes are added from Your Network, which is after the save: before it
      // — editing, a save that came back with an error, the save itself — and
      // after it, there is no step that shows them. A phase left as it was is
      // also what keeps a save error from being shown twice: the shell shows
      // one when the phase changes to it.
      final container = createContainer();
      final notifier = await onYourNetwork(container);
      when(() => mockPnpService.fetchMeshTopology())
          .thenAnswer((_) async => topology);

      for (final phase in const <PnpPhase>[
        WizardConfiguring(),
        WizardConfiguring(saveError: UnexpectedError()),
        WizardSaving(),
        WizardCheckingFirmware(),
        ready,
      ]) {
        notifier.setDemoPhase(phase);
        final before = container.read(pnpProvider);

        await notifier.refreshMeshNodes();

        expect(container.read(pnpProvider), same(before), reason: '$phase');
      }
      verifyNever(() => mockPnpService.fetchMeshTopology());
      container.dispose();
    });
  });

  // Note: saveChanges tests require complex SessionNotifier mocking.
  // The core logic is tested via integration tests.
  // Here we test the acknowledge call is made correctly via PnpStatusService unit tests.;

  group('PnpNotifier — WiFi save (#1000 / #1490 / #1491)', () {
    /// The router before #1000's reporter touched the form.
    final oldMain = PnpMainWifiSettings(
      ssid: 'OldHome',
      password: 'OldPass123',
      ssidRows: [
        uspRowId('Device.WiFi.SSID.1.'),
        uspRowId('Device.WiFi.SSID.2.')
      ],
      accessPointRows: [
        uspRowId('Device.WiFi.AccessPoint.1.'),
        uspRowId('Device.WiFi.AccessPoint.2.'),
      ],
    );
    final oldGuest = PnpGuestWifiSettings(
      enabled: false,
      ssid: 'OldHome-guest',
      password: 'OldGuest123',
      ssidRows: [
        uspRowId('Device.WiFi.SSID.3.'),
        uspRowId('Device.WiFi.SSID.4.')
      ],
      accessPointRows: [
        uspRowId('Device.WiFi.AccessPoint.3.'),
        uspRowId('Device.WiFi.AccessPoint.4.'),
      ],
    );
    final oldRouter = PnpWizardData(main: oldMain, guest: oldGuest);

    /// The PnP form as #1000's reporter fills it: main renamed and re-passworded,
    /// guest turned on, renamed and passworded.
    final editedWrite = PnpWifiWrite(
      main: Preservable(
        original: oldMain,
        current: oldMain.copyWith(ssid: 'NewHome', password: 'NewPass123'),
      ),
      guest: Preservable(
        original: oldGuest,
        current: oldGuest.copyWith(
          enabled: true,
          ssid: 'NewHome-guest',
          password: 'GuestPass123',
        ),
      ),
    );

    /// Types [editedWrite] into the two steps' drafts.
    void fillTheForm(ProviderContainer container) {
      container.read(pnpMainWifiDraftProvider.notifier)
        ..setSsid('NewHome')
        ..setPassword('NewPass123');
      container.read(pnpGuestWifiDraftProvider.notifier)
        ..setEnabled(true)
        ..setSsid('NewHome-guest')
        ..setPassword('GuestPass123');
    }

    late _CountingAuthCoordinator auth;

    /// The firmware stage's notifier in [createSaveContainer]: "no ota row", so
    /// a stage that runs ends at once instead of asking a router.
    late SpyFirmwareUpdateNotifier firmware;

    setUp(() {
      auth = _CountingAuthCoordinator();
      firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.notChecked(),
        readsBanksOnCheck: false,
      );
      when(() => mockPnpService.saveWifi(any()))
          .thenAnswer((_) async => PnpWifiWriteOutcome.confirmed);
      when(() => mockPnpService.checkRouterIsBack())
          .thenAnswer((_) async => 'SN123');
      when(() => mockPnpService.isWifiApplied(any()))
          .thenAnswer((_) async => true);
    });

    /// [createContainer] plus the save's three waits, shortened only where a case
    /// is about them, and a firmware stage that finishes at once.
    ProviderContainer createSaveContainer({
      Duration answerWindow = const Duration(seconds: 30),
      Duration pollInterval = Duration.zero,
      Duration saveDeadline = const Duration(milliseconds: 200),
      _CountingWifiDataNotifier? wifiData,
      List<Override> overrides = const [],
    }) {
      when(() => mockPnpStatusService.acknowledge(any()))
          .thenAnswer((_) async {});
      return _holdingTheFlow(ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          pnpServiceProvider.overrideWithValue(mockPnpService),
          pnpStatusServiceProvider.overrideWithValue(mockPnpStatusService),
          mutationGateProvider.overrideWithValue(MutationGate()),
          sessionProvider.overrideWith(() => SpySessionNotifier()),
          uspAuthCoordinatorProvider.overrideWithValue(auth),
          pnpWifiAnswerWindowProvider.overrideWithValue(answerWindow),
          pnpReconnectPollIntervalProvider.overrideWithValue(pollInterval),
          pnpSaveDeadlineProvider.overrideWithValue(saveDeadline),
          pnpReconnectBackoffProvider.overrideWithValue((_) => Duration.zero),
          // A save no longer runs the firmware stage — Your Network's Done does
          // (#1511 P5) — but the cases below that press Done reach it.
          firmwareUpdateNotifierProvider.overrideWith(() => firmware),
          if (wifiData != null) wifiDataProvider.overrideWith(() => wifiData),
          ...overrides,
        ],
      ));
    }

    /// Logs in the way the app does, so the state carries the serial number
    /// that the reconnect compares and the acknowledge is keyed on, enters the
    /// wizard on [oldRouter] and fills the form — then pins [phase], if given.
    Future<PnpNotifier> loggedIn(
      ProviderContainer container, [
      PnpPhase? phase,
    ]) async {
      stubWizardEntry(router: oldRouter);
      final notifier = container.read(pnpProvider.notifier);
      await notifier.startPostLoginFlow();
      fillTheForm(container);
      if (phase != null) notifier.setDemoPhase(phase);
      return notifier;
    }

    Future<PnpNotifier> saveFrom(ProviderContainer container) async {
      final notifier = await loggedIn(container);
      await notifier.saveChanges();
      return notifier;
    }

    test('writes the whole form once', () async {
      // Any WiFi write restarts every radio, so a second write would go out over
      // a network that is restarting — which is #1000, #1490 and #1491.
      final container = createSaveContainer();

      await saveFrom(container);

      verify(() => mockPnpService.saveWifi(editedWrite)).called(1);
      expect(container.read(pnpProvider).phase, isA<WizardYourNetwork>());
      container.dispose();
    });

    group('Save before Your Network (#1511 P5)', () {
      test(
          'a save that landed is acknowledged and opens Your Network — not '
          'the firmware stage', () async {
        final container = createSaveContainer();

        await saveFrom(container);

        final phase = container.read(pnpProvider).phase;
        expect(phase, isA<WizardYourNetwork>());
        verify(() => mockPnpStatusService.acknowledge('SN123')).called(1);
        expect(firmware.checkCalls, 0,
            reason: 'the firmware stage runs after Your Network (D6)');
        expect((phase as WizardYourNetwork).ready,
            const WizardWifiReady(ssid: 'NewHome', password: 'NewPass123'),
            reason: 'what the completion screen will show is what was written');
        container.dispose();
      });

      test(
          'Your Network\'s Done runs the firmware stage, then the completion '
          'screen shows what was written', () async {
        final container = createSaveContainer();
        final notifier = await saveFrom(container);
        final phases = <PnpPhase>[];
        container.listen(pnpProvider, (_, next) => phases.add(next.phase));

        await notifier.finishWizard();

        expect(firmware.checkCalls, 1);
        expect(phases.first, isA<WizardCheckingFirmware>());
        expect(container.read(pnpProvider).phase,
            const WizardWifiReady(ssid: 'NewHome', password: 'NewPass123'));
        verify(() => mockPnpStatusService.acknowledge('SN123')).called(1);
        container.dispose();
      });

      test('Done anywhere but Your Network does nothing', () async {
        // The footer offers it on Your Network only; this is the flow refusing
        // a stray call, e.g. a second tap once the stage is running.
        final container = createSaveContainer();
        final notifier = await loggedIn(container);
        final editing = container.read(pnpProvider);

        await notifier.finishWizard();

        expect(container.read(pnpProvider), same(editing));
        expect(firmware.checkCalls, 0);
        container.dispose();
      });
    });

    test('an answered write finishes setup without polling or reading back',
        () async {
      final container = createSaveContainer();

      await saveFrom(container);

      expect(auth.restoreCalls, 0);
      verifyNever(() => mockPnpService.isWifiApplied(any()));
      verify(() => mockPnpStatusService.acknowledge('SN123')).called(1);
      container.dispose();
    });

    test(
        'an unanswered write polls until the router is back and has applied '
        'it, then opens Your Network — no reconnect step', () async {
      // The guest-only case (bench 2.0.2): the browser drops when the radios
      // restart and rejoins the unchanged name by itself. Asking the user to
      // reconnect here would send them to do something that already happened.
      when(() => mockPnpService.saveWifi(any()))
          .thenAnswer((_) async => PnpWifiWriteOutcome.unanswered);
      var polls = 0;
      when(() => mockPnpService.checkRouterIsBack()).thenAnswer((_) async {
        if (++polls < 3) throw const NetworkError(detail: 'restarting');
        return 'SN123';
      });
      final container = createSaveContainer();
      final phases = <PnpPhase>[];
      container.listen(pnpProvider, (_, next) => phases.add(next.phase));

      await saveFrom(container);

      expect(polls, 3);
      expect(phases.whereType<WizardNeedsReconnect>(), isEmpty);
      expect(container.read(pnpProvider).phase, isA<WizardYourNetwork>());
      verify(() => mockPnpService.isWifiApplied(editedWrite)).called(1);
      container.dispose();
    });

    // #1910 retest (bench 2026-11-24): after a PnP rename, Wi-Fi Settings kept
    // showing the old name until a reload, because nothing refreshed the
    // app-wide Wi-Fi cache and no subscription pushes an SSID change.
    group('the app-wide Wi-Fi cache', () {
      late _CountingWifiDataNotifier wifiData;

      setUp(() => wifiData = _CountingWifiDataNotifier());

      /// [createSaveContainer] with the Wi-Fi cache already read once and kept
      /// alive, as an earlier visit to the dashboard leaves it.
      Future<ProviderContainer> containerWithWifiCached() async {
        final container = createSaveContainer(wifiData: wifiData);
        container.listen(wifiDataProvider, (_, __) {});
        await container.read(wifiDataProvider.future);
        return container;
      }

      Future<void> settle(ProviderContainer container) async {
        await Future<void>.delayed(Duration.zero);
        await container.read(wifiDataProvider.future);
      }

      test('a save that landed reads it again', () async {
        final container = await containerWithWifiCached();

        await saveFrom(container);
        await settle(container);

        expect(container.read(pnpProvider).phase, isA<WizardYourNetwork>());
        expect(wifiData.builds, 2);
        container.dispose();
      });

      test(
          'an unanswered write reads it again once the router shows it '
          'applied', () async {
        when(() => mockPnpService.saveWifi(any()))
            .thenAnswer((_) async => PnpWifiWriteOutcome.unanswered);
        final container = await containerWithWifiCached();

        await saveFrom(container);
        await settle(container);

        expect(container.read(pnpProvider).phase, isA<WizardYourNetwork>());
        expect(wifiData.builds, 2);
        container.dispose();
      });

      test('a refused write leaves it alone and goes back to the form',
          () async {
        // Only a write that landed is followed by a read: one taken while the
        // radios restart is not to be trusted (#1499).
        when(() => mockPnpService.saveWifi(any())).thenThrow(WriteRefusedError(
          summary: 's',
          refusals: const [],
        ));
        final container = await containerWithWifiCached();

        await saveFrom(container);
        await settle(container);

        expect(container.read(pnpProvider).phase, isA<WizardConfiguring>());
        expect(wifiData.builds, 1);
        container.dispose();
      });
    });

    test(
        'a write still pending at the end of its window is treated as '
        'unanswered, and frees the lock', () async {
      final pending = Completer<PnpWifiWriteOutcome>();
      when(() => mockPnpService.saveWifi(any()))
          .thenAnswer((_) => pending.future);
      final container = createSaveContainer(
        answerWindow: const Duration(milliseconds: 30),
      );

      await saveFrom(container);

      expect(container.read(pnpProvider).phase, isA<WizardYourNetwork>());
      verify(() => mockPnpService.isWifiApplied(editedWrite)).called(1);
      expect(container.read(mutationGateProvider).isLocked, isFalse,
          reason: 'the firmware stage takes this lock and gives up after 15 s; '
              'a write that may never answer must not keep holding it');
      pending.complete(PnpWifiWriteOutcome.unanswered);
      container.dispose();
    });

    test(
        'a router still unreachable at the deadline sends the user to '
        'reconnect', () async {
      // The rename case: the browser cannot rejoin a network it does not know.
      when(() => mockPnpService.saveWifi(any()))
          .thenAnswer((_) async => PnpWifiWriteOutcome.unanswered);
      when(() => mockPnpService.checkRouterIsBack())
          .thenThrow(const NetworkError(detail: 'gone'));
      final container = createSaveContainer(
        pollInterval: const Duration(milliseconds: 10),
        saveDeadline: const Duration(milliseconds: 60),
      );

      await saveFrom(container);

      final phase = container.read(pnpProvider).phase;
      expect(phase, isA<WizardNeedsReconnect>());
      expect((phase as WizardNeedsReconnect).writeUnanswered, isTrue);
      expect(phase.newSsid, 'NewHome');
      expect(auth.restoreCalls, greaterThan(1),
          reason: 'the router is polled, not asked once');
      // The router is out of reach; the acknowledge is an OPERATE and would
      // hang in the same restart.
      verifyNever(() => mockPnpStatusService.acknowledge(any()));
      container.dispose();
    });

    test(
        'a router that answers but never takes the change returns to the '
        'form with an error', () async {
      when(() => mockPnpService.saveWifi(any()))
          .thenAnswer((_) async => PnpWifiWriteOutcome.unanswered);
      when(() => mockPnpService.isWifiApplied(any()))
          .thenAnswer((_) async => false);
      final container = createSaveContainer(
        pollInterval: const Duration(milliseconds: 10),
        saveDeadline: const Duration(milliseconds: 60),
      );

      await saveFrom(container);

      final phase = container.read(pnpProvider).phase;
      expect(phase, isA<WizardConfiguring>(),
          reason: 'finishing here shows a network the router is not on');
      expect((phase as WizardConfiguring).saveError, isNotNull);
      verifyNever(() => mockPnpStatusService.acknowledge(any()));
      container.dispose();
    });

    test('a refused write returns to the form and says so (#1000)', () async {
      when(() => mockPnpService.saveWifi(any())).thenThrow(WriteRefusedError(
        summary: 'refused',
        refusals: const [],
      ));
      final container = createSaveContainer();

      await saveFrom(container);

      final phase = container.read(pnpProvider).phase;
      expect(phase, isA<WizardConfiguring>());
      expect((phase as WizardConfiguring).saveError, isA<WriteRefusedError>(),
          reason: 'returning to the form with nothing said is the defect: the '
              'reporter saw the guest page "shown twice"');
      expect(
          container.read(pnpMainWifiDraftProvider).settings, editedWrite.main,
          reason: 'what was typed is still there to send again');
      expect(container.read(pnpGuestWifiDraftProvider).settings,
          editedWrite.guest);
      expect(container.read(pnpWizardDraftsProvider).isDirty(), isTrue);
      container.dispose();
    });

    test(
        'a save that fails on something not a ServiceError still returns to '
        'the form (§13.4.3)', () async {
      // A bug of ours, not the router's answer: the saving screen has no
      // button, so the save must not stay on it.
      final bug = StateError('a bug in the save');
      when(() => mockPnpService.saveWifi(any())).thenThrow(bug);
      final container = createSaveContainer();

      await saveFrom(container);

      final phase = container.read(pnpProvider).phase;
      expect(phase, isA<WizardConfiguring>());
      final error = (phase as WizardConfiguring).saveError;
      expect(error, isA<UnexpectedError>());
      expect((error as UnexpectedError).originalError, same(bug));
      expect(container.read(pnpWizardDraftsProvider).isDirty(), isTrue,
          reason: 'what was typed is still there to send again');
      container.dispose();
    });

    test(
        'Save writes nothing while a step holds what its page refuses '
        '(#1816 review)', () async {
      // The back policy keeps the user off a later step, and the step's own
      // Save is disabled; this is the last line behind both.
      final container = createSaveContainer();
      final notifier = await loggedIn(container);
      container.read(pnpMainWifiDraftProvider.notifier).setPassword('abc');

      await notifier.saveChanges();

      verifyNever(() => mockPnpService.saveWifi(any()));
      expect(container.read(pnpProvider).phase, isA<WizardConfiguring>());
      container.dispose();
    });

    test(
        'a second Save while the first write is out sends no second SET '
        '(P4 AC 7)', () async {
      // The one phase guard saveChanges() keeps. A second SET would restart
      // every radio again under the first.
      final answer = Completer<PnpWifiWriteOutcome>();
      when(() => mockPnpService.saveWifi(any()))
          .thenAnswer((_) => answer.future);
      final container = createSaveContainer();
      final notifier = await loggedIn(container);

      final first = notifier.saveChanges();
      expect(container.read(pnpProvider).phase, isA<WizardSaving>());
      await notifier.saveChanges();
      answer.complete(PnpWifiWriteOutcome.confirmed);
      await first;

      verify(() => mockPnpService.saveWifi(any())).called(1);
      container.dispose();
    });

    test('an edit after a failed save does not show the error again', () async {
      // The edit goes to a draft (#1511 P4); the phase carrying the error is
      // left as it is, so the shell's listener — which fires when the phase
      // changes — cannot show it a second time.
      when(() => mockPnpService.saveWifi(any())).thenThrow(WriteRefusedError(
        summary: 'refused',
        refusals: const [],
      ));
      final container = createSaveContainer();
      await saveFrom(container);
      final shown = container.read(pnpProvider).phase;

      container.read(pnpMainWifiDraftProvider.notifier).setSsid('Edited');

      expect(container.read(pnpProvider).phase, same(shown));
      container.dispose();
    });

    test('a save that landed leaves every draft clean, holding what it wrote',
        () async {
      // So leaving Your Network or the completion screen does not ask about
      // unsaved changes.
      final container = createSaveContainer();

      await saveFrom(container);

      expect(container.read(pnpWizardDraftsProvider).isDirty(), isFalse);
      expect(container.read(pnpMainWifiDraftProvider).current,
          editedWrite.main.current);
      container.dispose();
    });

    group('the reconnect step', () {
      final unanswered = WizardNeedsReconnect(
        newSsid: 'NewHome',
        newPassword: 'NewPass123',
        write: editedWrite,
        writeUnanswered: true,
      );

      Future<ProviderContainer> nextFrom(WizardNeedsReconnect phase) async {
        final container = createSaveContainer();
        final notifier = await loggedIn(container, phase);
        await notifier.testReconnect();
        return container;
      }

      test('a write that did not land goes back to the form, with an error',
          () async {
        when(() => mockPnpService.isWifiApplied(any()))
            .thenAnswer((_) async => false);

        final container = await nextFrom(unanswered);

        final phase = container.read(pnpProvider).phase;
        expect(phase, isA<WizardConfiguring>());
        expect((phase as WizardConfiguring).saveError, isNotNull);
        verify(() => mockPnpService.isWifiApplied(any())).called(5);
        // Setup is not finished: the router never took the change.
        verifyNever(() => mockPnpStatusService.acknowledge(any()));
        container.dispose();
      });

      test(
          'a read-back that does not show the write yet is asked again, not '
          'taken for a lost write (#1816 review)', () async {
        // Right after a Wi-Fi reload the first GET can come back empty or with
        // the wrong table (#1499), or fail outright. One such read used to send
        // the user back to the form, where Save sends a second SET and every
        // radio restarts again.
        final answers = <Future<bool> Function()>[
          () async => throw const NetworkError(detail: 'still settling'),
          () async => false,
          () async => true,
        ];
        var call = 0;
        when(() => mockPnpService.isWifiApplied(any()))
            .thenAnswer((_) => answers[call++]());

        final container = await nextFrom(unanswered);

        expect(container.read(pnpProvider).phase, isA<WizardYourNetwork>());
        verify(() => mockPnpService.isWifiApplied(any())).called(3);
        verify(() => mockPnpStatusService.acknowledge('SN123')).called(1);
        container.dispose();
      });

      test(
          'a router that answered without the write and then went away keeps '
          'the step', () async {
        // The last attempt decides, as in the save's own poll: a router still
        // restarting is not one that lost the write.
        var call = 0;
        when(() => mockPnpService.checkRouterIsBack()).thenAnswer((_) async {
          if (call++ == 0) return 'SN123';
          throw const NetworkError(detail: 'gone again');
        });
        when(() => mockPnpService.isWifiApplied(any()))
            .thenAnswer((_) async => false);

        final container = await nextFrom(unanswered);

        expect(container.read(pnpProvider).phase, unanswered,
            reason: 'the next Next must still verify the write');
        container.dispose();
      });

      test('a write that landed is acknowledged, then opens Your Network',
          () async {
        final container = await nextFrom(unanswered);

        expect(container.read(pnpProvider).phase, isA<WizardYourNetwork>());
        verify(() => mockPnpService.isWifiApplied(editedWrite)).called(1);
        verify(() => mockPnpStatusService.acknowledge('SN123')).called(1);
        container.dispose();
      });

      test('a confirmed write is not asked about again', () async {
        final container = await nextFrom(WizardNeedsReconnect(
          newSsid: 'NewHome',
          newPassword: 'NewPass123',
          write: editedWrite,
        ));

        verifyNever(() => mockPnpService.isWifiApplied(any()));
        expect(container.read(pnpProvider).phase, isA<WizardYourNetwork>());
        container.dispose();
      });

      test(
          'a reconnect that fails on something not a ServiceError returns to '
          'the form (§13.4.3)', () async {
        // The reconnecting screen has no button either.
        when(() => mockPnpService.isWifiApplied(any()))
            .thenThrow(StateError('a bug in the read-back'));

        final container = await nextFrom(unanswered);

        final phase = container.read(pnpProvider).phase;
        expect(phase, isA<WizardConfiguring>());
        expect((phase as WizardConfiguring).saveError, isA<UnexpectedError>());
        verifyNever(() => mockPnpStatusService.acknowledge(any()));
        container.dispose();
      });

      test('a router still away after every attempt keeps the step', () async {
        when(() => mockPnpService.checkRouterIsBack())
            .thenThrow(const NetworkError(detail: 'gone'));

        final container = await nextFrom(unanswered);

        expect(container.read(pnpProvider).phase, unanswered,
            reason: 'the next Next must still verify the write');
        container.dispose();
      });
    });

    // ─── The Night Mode step (#1901) ───────────────────────────────────────

    /// A step on another USP service than the Wi-Fi: its own read decides
    /// whether the plan has it, and its own write goes out before the Wi-Fi SET
    /// (#1511's spike S5). A failure there does not stop setup.
    group('the Night Mode step (#1901)', () {
      /// What reached the router, in order: `night-mode` for a night mode
      /// save, `wifi` for the Wi-Fi SET.
      late List<String> sent;
      late _SpyNightModeNotifier nightMode;

      setUp(() {
        sent = [];
        nightMode = _SpyNightModeNotifier(sent);
        when(() => mockPnpService.saveWifi(any())).thenAnswer((_) async {
          sent.add('wifi');
          return PnpWifiWriteOutcome.confirmed;
        });
      });

      /// [createSaveContainer] on a router whose node lights read [lights].
      ProviderContainer nightContainer(
        NodeLightsUIModel lights, {
        Duration saveDeadline = const Duration(milliseconds: 200),
      }) =>
          createSaveContainer(saveDeadline: saveDeadline, overrides: [
            nodeLightDataProvider
                .overrideWith(() => FixedNodeLightDataNotifier(lights)),
            nightModeProvider.overrideWith(() => nightMode),
          ]);

      PnpNightModeDraftNotifier draftOf(ProviderContainer c) =>
          c.read(pnpNightModeDraftProvider.notifier);

      group('the plan', () {
        test('a router with a night_mode_LED row gets the step, last',
            () async {
          final container = nightContainer(NodeLightTestData.uiModel());
          addTearDown(container.dispose);

          await loggedIn(container);

          final plan = container.read(pnpProvider).plan!;
          expect(plan.stepIds, ['wifi', 'guest', 'night-mode', 'network']);
          expect(plan.saveStepId, 'night-mode');
        });

        test('its draft begins at what the router holds', () async {
          final container =
              nightContainer(NodeLightTestData.uiModel(nightModeEnabled: true));
          addTearDown(container.dispose);

          await loggedIn(container);

          expect(container.read(pnpNightModeDraftProvider).current.on, true,
              reason: 'night mode already on out of the box shows on, so a '
                  'Save the user did not touch it for leaves it on');
          expect(draftOf(container).isDirty(), false);
        });

        test('a router without Device.LEDs has no step', () async {
          final container =
              nightContainer(const NodeLightsUIModel.unsupported());
          addTearDown(container.dispose);

          await loggedIn(container);

          expect(container.read(pnpProvider).plan!.stepIds,
              ['wifi', 'guest', 'network']);
        });

        test(
            'a wizard retried after a failed read reads the node lights '
            'again', () async {
          // The L1 is not autoDispose, and a failed first read stays failed in
          // it: taken as is, the retry would have no step for the session.
          final service = _MockNodeLightService();
          var lightReads = 0;
          when(() => service.fetch(fresh: any(named: 'fresh')))
              .thenAnswer((_) async {
            if (lightReads++ == 0) throw const NetworkError(detail: 'blip');
            return NodeLightTestData.uiModel();
          });
          stubWizardEntry(router: oldRouter);
          var wifiReads = 0;
          when(() => mockPnpService.fetchWizardData()).thenAnswer((_) async {
            if (wifiReads++ == 0) throw const NetworkError(detail: 'blip');
            return oldRouter;
          });
          final container = createSaveContainer(overrides: [
            uspNodeLightServiceProvider.overrideWithValue(service),
            nightModeProvider.overrideWith(() => nightMode),
          ]);
          addTearDown(container.dispose);
          final notifier = container.read(pnpProvider.notifier);

          await notifier.startPostLoginFlow();
          expect(container.read(pnpProvider).phase, isA<WizardError>());
          await notifier.startPostLoginFlow();

          expect(container.read(pnpProvider).plan!.stepIds,
              ['wifi', 'guest', 'night-mode', 'network']);
          expect(lightReads, 2);
        });

        test(
            'a node lights read that never answers leaves the step out once '
            'the limit passes, and the wizard opens', () async {
          // The USP client puts no limit on a Get; this one would hold the
          // wizard on its loading screen for good.
          final container = createSaveContainer(overrides: [
            nodeLightDataProvider.overrideWith(_SilentNodeLightData.new),
            nightModeProvider.overrideWith(() => nightMode),
            pnpOwnStepReadLimitProvider
                .overrideWithValue(const Duration(milliseconds: 50)),
          ]);
          addTearDown(container.dispose);

          await loggedIn(container);

          expect(container.read(pnpProvider).phase, isA<WizardConfiguring>());
          expect(container.read(pnpProvider).plan!.stepIds,
              ['wifi', 'guest', 'network']);
        }, timeout: const Timeout(Duration(seconds: 5)));

        test(
            'a node lights read that fails leaves the step out, and the '
            'wizard still opens', () async {
          final container = createSaveContainer(overrides: [
            nodeLightDataProvider.overrideWith(_FailingNodeLightData.new),
            nightModeProvider.overrideWith(() => nightMode),
          ]);
          addTearDown(container.dispose);

          await loggedIn(container);

          expect(container.read(pnpProvider).phase, isA<WizardConfiguring>());
          expect(container.read(pnpProvider).plan!.stepIds,
              ['wifi', 'guest', 'network']);
        });
      });

      group('the save', () {
        test('the Night Mode write goes out before the Wi-Fi SET (S5)',
            () async {
          // Any Wi-Fi write restarts every radio and can cut the browser off,
          // so a write sent after it might never reach the router.
          final container = nightContainer(NodeLightTestData.uiModel());
          addTearDown(container.dispose);
          final notifier = await loggedIn(container);
          draftOf(container).setOn(true);

          await notifier.saveChanges();

          expect(sent, ['night-mode', 'wifi']);
          expect(nightMode.saved,
              [const NightModeSetting.scheduled(NightModeWindow.byDefault)]);
          final state = container.read(pnpProvider);
          expect(state.phase, isA<WizardYourNetwork>());
          expect(state.stepsNotSaved, isEmpty);
          expect(container.read(pnpWizardDraftsProvider).isDirty(), false);
        });

        test('a switch left where the router had it writes nothing', () async {
          final container =
              nightContainer(NodeLightTestData.uiModel(nightModeEnabled: true));
          addTearDown(container.dispose);
          final notifier = await loggedIn(container);

          await notifier.saveChanges();

          expect(sent, ['wifi']);
          expect(container.read(pnpProvider).stepsNotSaved, isEmpty);
        });

        for (final (name, error) in [
          ('a refused write', const NetworkError(detail: 'agent away')),
          ('something not a ServiceError', StateError('a bug of ours')),
        ]) {
          test(
              '$name does not stop setup: the Wi-Fi is still written, and '
              'Your Network says the step was not saved', () async {
            nightMode = _SpyNightModeNotifier(sent, error: error);
            final container = nightContainer(NodeLightTestData.uiModel());
            addTearDown(container.dispose);
            final notifier = await loggedIn(container);
            draftOf(container).setOn(true);

            await notifier.saveChanges();

            expect(sent, ['night-mode', 'wifi']);
            final state = container.read(pnpProvider);
            expect(state.phase, isA<WizardYourNetwork>());
            expect(state.stepsNotSaved, ['night-mode']);
            expect(container.read(pnpNightModeDraftProvider).current.on, false,
                reason: 'the step goes back to what the router held');
            expect(container.read(pnpWizardDraftsProvider).isDirty(), false,
                reason: 'a dirty draft would make leaving the wizard ask '
                    'about unsaved changes');
          });
        }

        test('a bug after a write that landed is a save error, not "not saved"',
            () async {
          // Only a write that failed is reported not saved: the router holds
          // this one.
          final container = createSaveContainer(overrides: [
            nodeLightDataProvider.overrideWith(
                () => FixedNodeLightDataNotifier(NodeLightTestData.uiModel())),
            nightModeProvider.overrideWith(() => nightMode),
            pnpNightModeDraftProvider
                .overrideWith(_DraftThatFailsToMarkSaved.new),
          ]);
          addTearDown(container.dispose);
          final notifier = await loggedIn(container);
          draftOf(container).setOn(true);

          await notifier.saveChanges();

          final state = container.read(pnpProvider);
          expect(state.phase, isA<WizardConfiguring>());
          expect((state.phase as WizardConfiguring).saveError, isNotNull);
          expect(state.stepsNotSaved, isEmpty);
          expect(sent, ['night-mode']);
        });

        test('a write that landed but was not read back counts as saved',
            () async {
          nightMode = _SpyNightModeNotifier(sent,
              error: const SavedButUnconfirmedError(
                  NetworkError(detail: 'read-back failed')));
          final container = nightContainer(NodeLightTestData.uiModel());
          addTearDown(container.dispose);
          final notifier = await loggedIn(container);
          draftOf(container).setOn(true);

          await notifier.saveChanges();

          expect(container.read(pnpProvider).stepsNotSaved, isEmpty);
          expect(container.read(pnpNightModeDraftProvider).current.on, true);
        });

        test('the note survives the reconnect step', () async {
          nightMode = _SpyNightModeNotifier(sent,
              error: const NetworkError(detail: 'agent away'));
          when(() => mockPnpService.saveWifi(any())).thenAnswer((_) async {
            sent.add('wifi');
            return PnpWifiWriteOutcome.unanswered;
          });
          when(() => mockPnpService.checkRouterIsBack())
              .thenThrow(const NetworkError(detail: 'gone'));
          final container = nightContainer(NodeLightTestData.uiModel());
          addTearDown(container.dispose);
          final notifier = await loggedIn(container);
          draftOf(container).setOn(true);

          await notifier.saveChanges();
          expect(
              container.read(pnpProvider).phase, isA<WizardNeedsReconnect>());
          when(() => mockPnpService.checkRouterIsBack())
              .thenAnswer((_) async => 'SN123');
          await notifier.testReconnect();

          final state = container.read(pnpProvider);
          expect(state.phase, isA<WizardYourNetwork>());
          expect(state.stepsNotSaved, ['night-mode']);
          expect(container.read(pnpWizardDraftsProvider).isDirty(), false);
        });

        test('the note survives a Wi-Fi write answered only after the poll',
            () async {
          nightMode = _SpyNightModeNotifier(sent,
              error: const NetworkError(detail: 'agent away'));
          when(() => mockPnpService.saveWifi(any())).thenAnswer((_) async {
            sent.add('wifi');
            return PnpWifiWriteOutcome.unanswered;
          });
          final container = nightContainer(NodeLightTestData.uiModel());
          addTearDown(container.dispose);
          final notifier = await loggedIn(container);
          draftOf(container).setOn(true);

          await notifier.saveChanges();

          final state = container.read(pnpProvider);
          expect(state.phase, isA<WizardYourNetwork>());
          expect(state.stepsNotSaved, ['night-mode']);
        });

        test(
            'saved, then the Wi-Fi refused: back on the form the step starts '
            'from what it wrote, so switching it back writes night mode off',
            () async {
          var wifiWrites = 0;
          when(() => mockPnpService.saveWifi(any())).thenAnswer((_) async {
            sent.add('wifi');
            if (wifiWrites++ == 0) {
              throw WriteRefusedError(
                summary: 'refused',
                refusals: const [],
              );
            }
            return PnpWifiWriteOutcome.confirmed;
          });
          final container = nightContainer(NodeLightTestData.uiModel());
          addTearDown(container.dispose);
          final notifier = await loggedIn(container);
          draftOf(container).setOn(true);

          await notifier.saveChanges();

          expect(container.read(pnpProvider).phase, isA<WizardConfiguring>());
          expect(draftOf(container).isDirty(), false,
              reason: 'the router holds what the step wrote');

          draftOf(container).setOn(false);
          await notifier.saveChanges();

          expect(sent, ['night-mode', 'wifi', 'night-mode', 'wifi']);
          expect(nightMode.saved, [
            const NightModeSetting.scheduled(NightModeWindow.byDefault),
            const NightModeSetting.on(),
          ]);
          expect(container.read(pnpProvider).phase, isA<WizardYourNetwork>());
        });

        test('a second save says only what that save could not write',
            () async {
          var nightWrites = 0;
          nightMode = _SpyNightModeNotifier(sent,
              errorFor: () => nightWrites++ == 0
                  ? const NetworkError(detail: 'agent away')
                  : null);
          var wifiWrites = 0;
          when(() => mockPnpService.saveWifi(any())).thenAnswer((_) async {
            sent.add('wifi');
            if (wifiWrites++ == 0) {
              throw WriteRefusedError(
                summary: 'refused',
                refusals: const [],
              );
            }
            return PnpWifiWriteOutcome.confirmed;
          });
          final container = nightContainer(NodeLightTestData.uiModel());
          addTearDown(container.dispose);
          final notifier = await loggedIn(container);
          draftOf(container).setOn(true);

          await notifier.saveChanges();
          expect(container.read(pnpProvider).stepsNotSaved, ['night-mode']);
          expect(draftOf(container).isDirty(), true,
              reason: 'not written, so still to send');

          await notifier.saveChanges();

          expect(sent, ['night-mode', 'wifi', 'night-mode', 'wifi']);
          expect(container.read(pnpProvider).stepsNotSaved, isEmpty);
        });
      });
    });
  });

  // ─── Firmware stage (#1553) ────────────────────────────────────────────────

  /// The stage that replaced the `TODO: Integrate FirmwareImages.fetch(usp)` stub.
  ///
  /// Driven through `saveChanges()` and then Your Network's Done, `finishWizard()`,
  /// rather than by calling the private method, because REQ-B0's claim is about
  /// *where* the stage sits: after the write has been committed and after Your
  /// Network (#1511 P5, D6), as a flow phase rather than a fourth form step.
  /// Entering it any other way would assert nothing about that.
  ///
  /// Every case below ends in [WizardWifiReady] — that is REQ-B3, and it is why
  /// each one asserts the phase as well as the thing it is really about: a branch
  /// that reached the right verdict and then stranded the wizard would be a
  /// regression this feature exists to prevent.
  group('PnpNotifier — firmware stage (#1553)', () {
    late SpyAppConnectionStateNotifier connection;

    /// Saved with the main WiFi untouched, so `saveChanges()` takes the arm that
    /// goes straight to Your Network. The reconnect arm is the other way there
    /// and has its own case; driving it here would mean five real
    /// `Future.delayed` backoffs — up to 62 seconds — per test.
    final savedRouter = PnpWizardData(
      main: PnpMainWifiSettings(
        ssid: 'ConfiguredSSID',
        password: 'ConfiguredPass123',
        ssidRows: [uspRowId('Device.WiFi.SSID.1.')],
        accessPointRows: [uspRowId('Device.WiFi.AccessPoint.1.')],
      ),
    );

    setUp(() {
      connection = SpyAppConnectionStateNotifier();

      when(() => mockPnpService.saveWifi(any()))
          .thenAnswer((_) async => PnpWifiWriteOutcome.confirmed);
      // The stage is entered through the real entry since #1511 P4, so the
      // state carries a serial and the save acknowledges.
      when(() => mockPnpStatusService.acknowledge(any()))
          .thenAnswer((_) async {});
    });

    /// The reboot deadline defaults to 200 ms rather than the production six
    /// minutes; the check deadline stays at its real fifteen seconds unless a case
    /// is *about* the deadline, so a spy that hangs fails the test instead of
    /// passing a shortened one.
    ProviderContainer createFirmwareContainer(
      SpyFirmwareUpdateNotifier firmware, {
      Override? banks,
      Duration checkDeadline = const Duration(seconds: 15),
      Duration rebootDeadline = const Duration(milliseconds: 200),
    }) {
      final container = _holdingTheFlow(ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          pnpServiceProvider.overrideWithValue(mockPnpService),
          pnpStatusServiceProvider.overrideWithValue(mockPnpStatusService),
          mutationGateProvider.overrideWithValue(MutationGate()),
          sessionProvider.overrideWith(() => SpySessionNotifier()),
          firmwareUpdateNotifierProvider.overrideWith(() => firmware),
          appConnectionStateProvider.overrideWith(() => connection),
          banks ??
              firmwareBanksDataProvider.overrideWith(() =>
                  FixedFirmwareBanksDataNotifier(gateFirmwareBanksWithOta)),
          pnpFirmwareCheckDeadlineProvider.overrideWithValue(checkDeadline),
          pnpFirmwareRebootDeadlineProvider.overrideWithValue(rebootDeadline),
          // A save whose write goes unanswered polls the router before this
          // stage; kept short and off the real re-login so a case that reaches it
          // fails fast instead of waiting out the production minute.
          uspAuthCoordinatorProvider
              .overrideWithValue(_CountingAuthCoordinator()),
          pnpReconnectPollIntervalProvider.overrideWithValue(Duration.zero),
          pnpSaveDeadlineProvider
              .overrideWithValue(const Duration(milliseconds: 50)),
        ],
      ));
      // Mounts the connection notifier. [SpyAppConnectionStateNotifier.publish] is
      // a state write, and a `Notifier` nothing has read yet has no element to
      // write to — it throws `LateInitializationError`, which `_checkFirmware`
      // catches as "the stage did not complete". The tests still went green: the
      // install had already been dispatched, so every assertion about it held
      // while the reboot wait underneath was never entered. The timing assertions
      // below are what would now notice.
      container.read(appConnectionStateProvider);
      return container;
    }

    /// Enters the wizard at the form, saves, presses Your Network's Done, and
    /// returns every phase published on the way — the intermediate ones matter as
    /// much as the last. [rename], if given, is typed into the Wi-Fi step first.
    /// A save that did not reach Your Network leaves Done doing nothing.
    Future<List<PnpPhase>> runStage(
      ProviderContainer container, {
      String? rename,
    }) async {
      final published = <PnpPhase>[];
      container.listen(
        pnpProvider,
        (_, next) => published.add(next.phase),
        fireImmediately: false,
      );
      stubWizardEntry(router: savedRouter);
      final notifier = container.read(pnpProvider.notifier);
      await notifier.startPostLoginFlow();
      if (rename != null) {
        container.read(pnpMainWifiDraftProvider.notifier).setSsid(rename);
      }
      published.clear();
      await notifier.saveChanges();
      await notifier.finishWizard();
      return published;
    }

    /// How long the router takes to come back after the flash.
    ///
    /// The delay is not decoration: it is the only observable difference between a
    /// stage that awaited the run's reboot wait and one that fell out of it — the
    /// cases using this assert the elapsed time is at least this long.
    const comeBackDelay = Duration(milliseconds: 20);

    test(
        'a router with no ota row finishes setup, and logs no error '
        '(REQ-B1 branches 1 and 2)', () async {
      // `notChecked` is what `checkForUpdate()` returns when the image table has
      // no `ota` instance — an OEM or rebadged build, which is a property of the
      // device rather than a fault.
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.notChecked(),
      );
      final container = createFirmwareContainer(firmware);

      await runStage(container);

      final state = container.read(pnpProvider);
      expect(state.phase, isA<WizardWifiReady>());
      expect(firmware.installedOtaInstances, isEmpty);
      expect(firmware.reboots, 0);
      container.dispose();
    });

    test('a check that found nothing finishes setup (REQ-B1 branch 3)',
        () async {
      // The requirement calls this `Available=false`. It is read through a
      // dispatched check rather than off the field, because the router publishes
      // `Available=false` both when a check found nothing *and* when no check has
      // ever run — which is every factory-fresh router at first connection.
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.noUpdateFound(),
      );
      final container = createFirmwareContainer(firmware);

      await runStage(container);

      final state = container.read(pnpProvider);
      expect(state.phase, isA<WizardWifiReady>());
      expect(firmware.checkCalls, 1);
      expect(firmware.installedOtaInstances, isEmpty);
      container.dispose();
    });

    test(
        'an available update is installed on the ota instance '
        '(REQ-B1 branch 4)', () async {
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult:
            const FirmwareOtaCheckResult.updateAvailable(version: '1.0.17.1'),
        rebootTakes: comeBackDelay,
      );
      final container = createFirmwareContainer(firmware);

      final stopwatch = Stopwatch()..start();
      final published = await runStage(container);
      stopwatch.stop();

      // Row 3 of `gateFirmwareBanksWithOta` is the `ota` alias; rows 1 and 2 are
      // the NAND banks, and dispatching at one of those would flash the wrong
      // thing.
      expect(firmware.installedOtaInstances, [3]);
      expect(firmware.reboots, 1);
      // PnP's own deadline, and no verify: the credentials screen is the landing
      // whatever the router does (REQ-B3), so the outcome would be read by nobody.
      expect(firmware.rebootDeadline, const Duration(milliseconds: 200));
      expect(firmware.verifyAfterReboot, isFalse);
      // It waited for the router to come back rather than falling out of the wait.
      expect(stopwatch.elapsed, greaterThanOrEqualTo(comeBackDelay),
          reason:
              'the stage returned before the router came back, so the reboot '
              'wait was skipped or threw');
      // The locked phase is published *before* the dispatch, carrying the version
      // the check named — that is the screen REQ-B2 asks for.
      expect(
        published.whereType<WizardUpdatingFirmware>().map((p) => p.version),
        ['1.0.17.1'],
      );
      expect(container.read(pnpProvider).phase, isA<WizardWifiReady>());
      container.dispose();
    });

    test(
        'an unreadable banks row cannot dispatch an install '
        '(REQ-B1 branch 4 guard)', () async {
      // `hasError` is read before `valueOrNull` because Riverpod keeps the
      // previous value on an `AsyncError`. Reading the value first would dispatch
      // a flash against a row from a read that has since failed.
      final banks = StaleFirmwareBanksDataNotifier();
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.updateAvailable(),
        // The spy must not re-await the future here: on an `AsyncError` that read
        // rethrows the cached error, which would land the stage in REQ-B3's
        // `catch` instead of in the guard this case is about.
        readsBanksOnCheck: false,
      );
      final container = createFirmwareContainer(
        firmware,
        banks: firmwareBanksDataProvider.overrideWith(() => banks),
      );
      // Read good, then fail — the state `refresh()` leaves behind, with the last
      // good `ota` row still attached to the error.
      await container.read(firmwareBanksDataProvider.future);
      banks.failWhileKeepingValue();
      expect(container.read(firmwareBanksDataProvider).valueOrNull, isNotNull);

      await runStage(container);

      expect(firmware.installedOtaInstances, isEmpty);
      expect(container.read(pnpProvider).phase, isA<WizardWifiReady>());
      container.dispose();
    });

    test('PnP still completes when the USP read throws (REQ-B3)', () async {
      final firmware = SpyFirmwareUpdateNotifier(
        checkError: const NetworkError(detail: 'no route to router'),
      );
      final container = createFirmwareContainer(firmware);

      await runStage(container);

      final state = container.read(pnpProvider);
      expect(state.phase, isA<WizardWifiReady>());
      expect(firmware.installedOtaInstances, isEmpty);
      container.dispose();
    });

    test('a check that never answers is abandoned at the deadline (REQ-B3)',
        () async {
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.updateAvailable(),
        checkDelay: const Duration(seconds: 30),
      );
      final container = createFirmwareContainer(
        firmware,
        checkDeadline: const Duration(milliseconds: 20),
      );

      await runStage(container);

      expect(container.read(pnpProvider).phase, isA<WizardWifiReady>());
      expect(firmware.installedOtaInstances, isEmpty);
      container.dispose();
    });

    test(
        'a router that does not come back still shows the credentials '
        '(REQ-B3)', () async {
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.updateAvailable(),
        // The flash took the router with it, and it does not come back.
        rebootTakes: const Duration(minutes: 1),
      );
      const deadline = Duration(milliseconds: 30);
      final container =
          createFirmwareContainer(firmware, rebootDeadline: deadline);

      final stopwatch = Stopwatch()..start();
      await runStage(container);
      stopwatch.stop();

      expect(firmware.installedOtaInstances, [3]);
      // It really waited, and it really stopped: the deadline is the behaviour
      // here, so a stage that gave up early would be a different requirement.
      expect(stopwatch.elapsed, greaterThanOrEqualTo(deadline));
      // The credentials are exactly what a user with an unreachable router needs.
      expect(container.read(pnpProvider).phase, isA<WizardWifiReady>());
      container.dispose();
    });

    test('the shared firmware notifier is not left mid-install', () async {
      // `isUpdating` is what `_firmwareExitGuard` in `route_usp_dashboard.dart`
      // silently vetoes the back arrow on, so a phase left set here would follow
      // the user to the firmware page and trap them there.
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.updateAvailable(),
        rebootTakes: comeBackDelay,
      );
      final container = createFirmwareContainer(firmware);

      await runStage(container);

      expect(firmware.cancelCalls, 1);
      expect(
          container.read(firmwareUpdateNotifierProvider).isUpdating, isFalse);
      container.dispose();
    });

    test('an install the router failed is also cleaned up', () async {
      // The discriminator for cleaning up unconditionally instead of
      // `if (isUpdating)`. That flag is `phase != idle && != done && != failed`,
      // so it is false for exactly the phase this case leaves behind — and a
      // `failed` left on the shared notifier is what shows the user "Update
      // Failed", with a Try Again, for an attempt PnP chose never to report.
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.updateAvailable(),
        installResult: const FirmwareInstallResult(
          verdict: FirmwareInstallVerdict.timedOut,
          rawState: '1',
        ),
        installLeavesPhase: FirmwareUpdatePhase.failed,
      );
      final container = createFirmwareContainer(firmware);

      await runStage(container);

      expect(firmware.installedOtaInstances, [3]);
      expect(firmware.cancelCalls, 1,
          reason:
              'a failed install is a phase left set, the same as a busy one');
      expect(container.read(firmwareUpdateNotifierProvider).phase,
          FirmwareUpdatePhase.idle);
      // A verdict that is not `flashing` has no reboot behind it, so nothing is
      // waited for — and setup still finishes.
      expect(firmware.reboots, 0);
      expect(container.read(pnpProvider).phase, isA<WizardWifiReady>());
      container.dispose();
    });

    test('a failure in the stage\'s own cleanup still finishes setup (REQ-B3)',
        () async {
      // The discriminator for where the `try` starts. Everything the stage does —
      // the keep-alive, the `ref.read`, the cancel — is inside it, not just the
      // part that talks to the router. `cancel()` writes `state` on an autoDispose
      // notifier, so it can throw for reasons that have nothing to do with the
      // update; with the cleanup outside the `try` that throw would escape into
      // `saveChanges()`, which reverts to the form with an error banner over a
      // network that was configured and flashed successfully.
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.updateAvailable(),
        rebootTakes: comeBackDelay,
        cancelError: StateError('notifier was disposed'),
      );
      final container = createFirmwareContainer(firmware);

      await runStage(container);

      expect(firmware.cancelCalls, 1);
      final state = container.read(pnpProvider);
      expect(state.phase, isA<WizardWifiReady>());
      expect((state.phase as WizardWifiReady).ssid, 'ConfiguredSSID');
      container.dispose();
    });

    test('exactly one reconnect is in flight for the firmware reboot (REQ-B5)',
        () async {
      // The recovery framework owns this reboot. PnP's own reconnect —
      // `testReconnect()`, with its backoff and `restoreSession` — must not also
      // be running: two loops on one reboot would race for the same WASM session.
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.updateAvailable(),
        rebootTakes: comeBackDelay,
      );
      final container = createFirmwareContainer(firmware);

      await runStage(container);

      expect(firmware.reboots, 1);
      verifyNever(() => mockPnpService.checkRouterIsBack());
      container.dispose();
    });

    test(
        'a router not back from the WiFi write does not start the firmware '
        'stage (REQ-B5)', () async {
      // The other half of "one reconnect path": while the router is unreachable
      // after the WiFi write, the save hands off to `WizardNeedsReconnect` and the
      // firmware stage does not begin until `testReconnect()` has brought it
      // back. Sequential by construction.
      when(() => mockPnpService.saveWifi(any()))
          .thenAnswer((_) async => PnpWifiWriteOutcome.unanswered);
      when(() => mockPnpService.checkRouterIsBack())
          .thenThrow(const NetworkError(detail: 'restarting'));
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.updateAvailable(),
      );
      final container = createFirmwareContainer(firmware);

      await runStage(container, rename: 'RenamedSSID');

      expect(container.read(pnpProvider).phase, isA<WizardNeedsReconnect>());
      expect(firmware.checkCalls, 0);
      container.dispose();
    });

    test('the completion screen shows what was just configured (REQ-B4)',
        () async {
      // REQ-B4's acceptance criterion, and the whole of it since 2026-09-16: the
      // credentials survive the firmware stage — including the router reboot inside
      // it — and are the ones the user just set.
      //
      // They survive because `WizardWifiReady` is built before the stage runs and
      // the reboot is the *router's*: the SPA is not reloaded, `pnpProvider` is
      // held for the whole stage (in the app by `PnpFlowShell`, here by
      // `_holdingTheFlow` — #1511 P3), and there is one container. This used to also assert a
      // `FlutterSecureStorage` copy read back through a fresh store; that copy is
      // deleted — see `WizardWifiReady`'s doc for the two measurements that retired
      // it, one of which is that `read()` never had a production caller.
      final firmware = SpyFirmwareUpdateNotifier(
        checkResult: const FirmwareOtaCheckResult.updateAvailable(),
        rebootTakes: comeBackDelay,
      );
      final container = createFirmwareContainer(firmware);

      await runStage(container);

      final phase = container.read(pnpProvider).phase;
      expect(phase, isA<WizardWifiReady>());
      expect((phase as WizardWifiReady).ssid, 'ConfiguredSSID');
      expect(phase.password, 'ConfiguredPass123');
      container.dispose();
    });
  });
}
