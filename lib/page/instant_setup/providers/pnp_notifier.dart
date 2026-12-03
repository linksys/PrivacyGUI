import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/_shared/models/mesh_topology_info.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_update_state.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_banks_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_update_notifier.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_write.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_providers.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_setting_steps_provider.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_wifi_draft_provider.dart';
import 'package:privacy_gui/page/instant_setup/services/pnp_service.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';

/// PnP state machine notifier.
///
/// Uses a synchronous notifier (not AsyncNotifier) because the flow has
/// discrete phase transitions rather than a single async build().
///
/// `autoDispose`, alive while `PnpFlowShell` watches it — see [pnpProvider].
class PnpNotifier extends AutoDisposeNotifier<PnpState> {
  PnpService get _svc => ref.read(pnpServiceProvider);

  /// Side-effect free on purpose: the flow is started by its entry, never by
  /// being read (see [pnpProvider]).
  @override
  PnpState build() => PnpState.initial();

  // ══════════════════════════════════════════════════════════
  // Admin Phase
  // ══════════════════════════════════════════════════════════

  /// Entry point — called once when PnpEntryView mounts.
  ///
  /// User is already authenticated (login handled by LoginLocalView).
  /// This method fetches device info and checks internet connectivity.
  ///
  /// Once the wizard has a plan this does nothing: the plan is built once per
  /// flow and never recomputed (#1511 P4, D2), and a flow that has one is past
  /// its entry. A new run is a new flow — leaving `/pnp` ends this one.
  Future<void> startPostLoginFlow() async {
    if (state.plan != null) {
      logger.w('[PnP] startPostLoginFlow on a flow already in the wizard — '
          'ignored');
      return;
    }
    state = state.copyWith(phase: const AdminCheckingInternet());

    try {
      final result = await _svc.checkFactoryDefault();
      state = state.copyWith(
        serialNumber: result.serialNumber,
        modelName: result.modelName,
      );

      await _checkInternet();
    } on ServiceError catch (e) {
      // Reading device info failed (e.g. USP GET returned empty). This is a
      // read failure, not "no internet" — surface it as such.
      logger.e('[PnP] startPostLoginFlow read failure: $e (code=${e.code})');
      state = state.copyWith(
        phase: AdminReadFailure(code: e.code, detail: '$e'),
      );
    } catch (e, stack) {
      // Constitution §13.4.3: the checking screen has no button. The services
      // type every answer from the router, so this is a bug of ours — the
      // read-failure card says so and offers Try again and Log out.
      logger.e('[PnP] The entry check failed outside the services',
          error: e, stackTrace: stack);
      state = state.copyWith(phase: const AdminReadFailure());
    }
  }

  /// Constitution §13.4.3: what a method that set a phase with no way out lets
  /// escape, typed for the failure phase it lands on.
  ///
  /// A `ServiceError` stays what it is. Anything else is not the router's answer
  /// — the services type all of those — but a bug of ours, so it is logged with
  /// its stack and becomes an `UnexpectedError`.
  ServiceError _typed(String what, Object error, StackTrace stack) {
    if (error is ServiceError) return error;
    logger.e('[PnP] $what failed outside the services',
        error: error, stackTrace: stack);
    return UnexpectedError(originalError: error);
  }

  /// The entry's internet check, then the wizard or the hand-off.
  ///
  /// Catches `ServiceError` only. That is complete because its one caller,
  /// [startPostLoginFlow], ends in the §13.4.3 catch: a second caller must
  /// bring one of its own, or the checking screen has no way out again.
  Future<void> _checkInternet() async {
    try {
      final hasInternet = await _svc.checkInternetConnected();
      if (hasInternet) {
        state = state.copyWith(phase: const AdminInternetConnected());
        await _initWizard();
      } else {
        // Hand off. The troubleshooting flow reads the WAN for its own forms.
        state = state.copyWith(phase: const NoInternet());
      }
    } on ServiceError catch (e) {
      // The WAN read threw — we could NOT determine the WAN state (router
      // unreachable / USP GET returned empty). This is distinct from the router
      // confirming "no internet" (which returns false above, no throw), so we
      // must not collapse it into NoInternet.
      logger.e('[PnP] Internet check read failure: $e (code=${e.code})');
      state = state.copyWith(
        phase: AdminReadFailure(code: e.code, detail: '$e'),
      );
    }
  }

  // ══════════════════════════════════════════════════════════
  // Wizard Phase
  // ══════════════════════════════════════════════════════════

  /// Read the router's Wi-Fi and mesh nodes, build the plan, and enter the
  /// steps.
  ///
  /// **The plan is built here, once, and nothing recomputes it** (#1511 P4,
  /// D2): which setting steps the wizard has is decided by what this read
  /// returned, against each step's inclusion condition (`kPnpSettingSteps`).
  /// The drafts begin at the same read.
  ///
  /// A step with a read of its own (`PnpSettingStep.read`, #1901) runs it
  /// here, beside the Wi-Fi read: the plan waits for both.
  Future<void> _initWizard() async {
    state = state.copyWith(phase: const WizardInitializing());

    try {
      final results = await Future.wait([
        _svc.fetchWizardData(),
        _svc.fetchMeshTopology(),
        _readOwnSteps(),
      ]);
      final router = results[0] as PnpWizardData;
      final mesh = results[1] as MeshTopologyInfo;
      final offRouter = results[2] as Set<String>;
      _enterSteps(router, mesh.nodes, offRouter: offRouter);
    } on ServiceError catch (e) {
      logger.e('[PnP] Wizard init failed: $e');
      state = state.copyWith(phase: WizardError(error: e));
    } catch (e, stack) {
      // Constitution §13.4.3: the spinner has no button — building the plan or
      // a draft is code of ours, not a service's.
      state = state.copyWith(
          phase: WizardError(error: _typed('Wizard init', e, stack)));
    }
  }

  /// Builds the plan for [router], begins the drafts of its steps, and enters
  /// them.
  ///
  /// The flow **listens** to each draft it begins, which is what keeps the
  /// drafts alive: they are `autoDispose`, and a step's page is unmounted when
  /// the user moves on. So a draft lives exactly as long as the flow, and only
  /// the plan's steps have one.
  void _enterSteps(
    PnpWizardData router,
    List<NodeEntity> meshNodes, {
    Set<String> offRouter = const {},
  }) {
    final plan = buildPnpFlowPlan(router, offRouter: offRouter);
    for (final id in plan.settingStepIds) {
      final draft = pnpSettingStep(id).draft;
      ref.listen(draft, (_, __) {});
      ref.read(draft).begin(router);
    }
    state = state.copyWith(
      plan: plan,
      meshNodes: meshNodes,
      phase: const WizardConfiguring(),
    );
  }

  /// Reads the mesh nodes again, for the Your Network step after an add (#1734).
  ///
  /// **Your Network's, and only its** (#1511 P5): nodes are added there, after
  /// the save, so anywhere else this asks the router nothing.
  ///
  /// Replaces [PnpState.meshNodes] and nothing else. Since #1511 P4 the nodes
  /// are flow data rather than part of the phase, so an answer that lands after
  /// the user has pressed Done cannot clobber the firmware stage Done started.
  ///
  /// An empty answer keeps the list it had. The controller is always a row of
  /// its own DataElements, so a network that had nodes and reads none has not
  /// lost them: [PnpService.fetchMeshTopology] answers a failed read with an
  /// empty topology rather than throwing.
  Future<void> refreshMeshNodes() async {
    if (state.phase is! WizardYourNetwork) return;
    final mesh = await _svc.fetchMeshTopology();
    if (mesh.nodes.isEmpty) {
      logger.w('[PnP] Mesh re-read returned no nodes; keeping the '
          '${state.meshNodes.length} the step showed');
      return;
    }
    state = state.copyWith(meshNodes: mesh.nodes);
  }

  /// Runs every step's own read at once, and returns the steps the router
  /// does not have (#1901). A read never throws (`PnpSettingStep.read`).
  ///
  /// A read that has not answered by [pnpOwnStepReadLimitProvider] counts as
  /// a router without the step, so that it cannot hold the wizard up.
  Future<Set<String>> _readOwnSteps() async {
    final limit = ref.read(pnpOwnStepReadLimitProvider);
    final steps = [
      for (final step in kPnpSettingSteps)
        if (step.read != null) step,
    ];
    final answers = await Future.wait([
      for (final step in steps)
        step.read!(ref).timeout(limit, onTimeout: () {
          logger.w('[PnP] the ${step.id} step\'s read did not answer within '
              '${limit.inSeconds} s, so the plan leaves the step out');
          return false;
        }),
    ]);
    return {
      for (final (i, step) in steps.indexed)
        if (!answers[i]) step.id,
    };
  }

  // ─── Save ────────────────────────────────────────────────

  /// Save the WiFi form in one write, wait for the router to be reachable again,
  /// acknowledge setup and open Your Network.
  ///
  /// **Pressed on the last setting step** (#1511 P5): Your Network comes after
  /// it, so a node added there joins with what this writes (D3). The firmware
  /// stage is not run from here any more but from Your Network's Done,
  /// [finishWizard] (D6).
  ///
  /// **One write.** Any WiFi write restarts every radio — main network included,
  /// even for a guest-only change (bench, FLWRT 2.0.2) — so only the first of
  /// several writes ever had a live connection under it ([PnpService.saveWifi]).
  ///
  /// **Then poll, and only then ask the user.** After the write the browser is
  /// usually cut off for a while: the router is restarting WiFi, and a client on
  /// a network whose name did not change rejoins on its own (bench, 2.0.2:
  /// dropped 14 s after a guest-only write, back 9 s later). So when the write's
  /// answer does not come, the router is polled
  /// ([pnpReconnectPollIntervalProvider]) until it answers *and* reads back what
  /// was written, or [pnpSaveDeadlineProvider] runs out. Only then is the user
  /// sent to the reconnect step — the case where they have to join a network by
  /// hand, which is every main-WiFi rename.
  ///
  /// "Reachable but not applied yet" is a "not yet", not a failure, until the
  /// deadline: a router can answer a poll before it has finished applying a
  /// write that outlasted [pnpWifiAnswerWindowProvider].
  ///
  /// **The form is never re-entered silently.** A refusal lands on
  /// [WizardConfiguring] with its `saveError` set, which the shell shows —
  /// before this, the error went into a field no view read, which is what the
  /// #1000 report describes as the guest page "appearing twice". The drafts keep
  /// what was typed, and the URL keeps the step Save was pressed on.
  ///
  /// **One save at a time.** The phase check below is the only one left of the
  /// twelve this notifier had (#1511 P4 AC 7): the other eleven guarded the
  /// field writers and the node re-read against the editing window, and the
  /// writers are the drafts' now. This one guards the write itself — a second
  /// call while the first is out must not send a second SET.
  Future<void> saveChanges() async {
    if (state.phase is! WizardConfiguring) return;
    final plan = state.plan;
    final unfinished =
        plan == null ? null : pnpFirstUnfinishedStepId(plan, ref.read);
    if (unfinished != null) {
      // The back policy keeps the user off any step after it, and a step's
      // own Save is disabled while it is not ready. This is the last line:
      // nothing writes a draft its page refused (#1816 review).
      logger.w('[PnP] Save refused: the $unfinished step cannot be saved');
      return;
    }
    final write = _collectWrite();

    state = state.copyWith(phase: const WizardSaving());
    try {
      await _save(write);
    } catch (e, stack) {
      // Constitution §13.4.3: the saving screen has no button, so what `_save`
      // lets escape goes back to the form, as a refused write does.
      _returnToForm(_typed('Save', e, stack));
    }
  }

  /// [saveChanges] once the saving screen is up: write, wait for the answer or
  /// for the router, and finish into Your Network — or go back to the form.
  ///
  /// The steps with a write of their own go first, then the Wi-Fi (#1901,
  /// S5): see `PnpSettingStep.saveBeforeWifi`.
  Future<void> _save(PnpWifiWrite write) async {
    // Awaited first: `state.copyWith(stepsNotSaved: await …)` would copy the
    // state from before the writes.
    final notSaved = await _saveOwnSteps();
    state = state.copyWith(stepsNotSaved: notSaved);
    final sinceWrite = Stopwatch()..start();

    final PnpWifiWriteOutcome outcome;
    try {
      outcome = await _writeWifi(write);
    } on ServiceError catch (e) {
      logger.e('[PnP] Save failed: $e');
      _returnToForm(e);
      return;
    }

    if (outcome == PnpWifiWriteOutcome.unanswered) {
      final reached = await _pollUntilApplied(write, sinceWrite);
      if (reached == _PollResult.notApplied) {
        logger.w('[PnP] router is back but never took the WiFi change — '
            'back to the form');
        _returnToForm(const UnexpectedError());
        return;
      }
      if (reached == _PollResult.unreachable) {
        logger.i('[PnP] router not reachable by the save deadline — asking '
            'the user to reconnect');
        state = state.copyWith(
          phase: WizardNeedsReconnect(
            newSsid: write.reconnectSsid,
            newPassword: write.reconnectPassword,
            write: write,
            writeUnanswered: true,
          ),
        );
        return;
      }
    }

    try {
      await _finishSave(write);
    } on ServiceError catch (e) {
      logger.e('[PnP] Save failed after the WiFi write: $e');
      _returnToForm(e);
    }
  }

  /// Sends every planned step's own write, in plan order, one at a time, and
  /// returns the steps whose write failed (#1901).
  ///
  /// A failure does not stop the save: the step is not the network, so setup
  /// carries on with the Wi-Fi and Your Network says which step was not saved
  /// (the failure policy decided on #1901). Anything thrown counts, typed or
  /// not, for the same reason.
  ///
  /// A write that landed marks its draft saved at once, not with the Wi-Fi
  /// drafts in [_finishSave]: the Wi-Fi write may still fail and send the user
  /// back to the form, where that step's draft has to start from what the
  /// router now holds, so that a second Save writes only what changed since.
  /// It is outside the catch, so that only a write that failed is reported
  /// not saved: a throw from it is a bug of ours after a write that landed,
  /// and reaches [saveChanges]' own catch-all like a throw from [_finishSave]'s.
  Future<List<String>> _saveOwnSteps() async {
    final notSaved = <String>[];
    for (final id in state.plan?.settingStepIds ?? const <String>[]) {
      final step = pnpSettingStep(id);
      final save = step.saveBeforeWifi;
      if (save == null) continue;
      try {
        await save(ref);
      } on ServiceError catch (e) {
        logger.e('[PnP] the $id step was not saved; setup carries on',
            error: e);
        notSaved.add(id);
        continue;
      } catch (e, stack) {
        // Not the router's answer but a bug in the step's write. The step is
        // still not the network, so setup carries on (§13.4.3's reasoning).
        logger.e(
            '[PnP] the $id step failed outside its service; setup carries on',
            error: e,
            stackTrace: stack);
        notSaved.add(id);
        continue;
      }
      ref.read(step.draft).markAsSaved();
    }
    return notSaved;
  }

  /// What the steps' drafts hold, as one write.
  ///
  /// Naming the two Wi-Fi drafts is the save's one step-specific line: both go
  /// out in one Wi-Fi SET (see `kPnpSettingSteps`).
  PnpWifiWrite _collectWrite() => PnpWifiWrite(
        main: ref.read(pnpMainWifiDraftProvider).settings,
        guest: state.plan?.settingStepIds.contains(kPnpGuestStepId) == true
            ? ref.read(pnpGuestWifiDraftProvider).settings
            : null,
      );

  /// The WiFi write, with "no answer in time" folded into
  /// [PnpWifiWriteOutcome.unanswered] rather than thrown.
  ///
  /// The lock's own timeout is the window, so the lock is released when the
  /// window ends even though the request may still be in flight — the same thing
  /// the lock does for any hung call. Holding it for the request's full lifetime
  /// (up to 288 s measured) would starve the firmware stage that follows: its
  /// check takes this lock and gives up after 15 s.
  ///
  /// The window running out is the lock's [TimeoutError] (#1831). Nothing in
  /// `saveWifi` raises one of its own, so that arm is "no answer", not a fault.
  Future<PnpWifiWriteOutcome> _writeWifi(PnpWifiWrite write) async {
    try {
      return await ref.read(uspMutationLockProvider).withLock(
            () => _svc.saveWifi(write),
            timeout: ref.read(pnpWifiAnswerWindowProvider),
          );
    } on TimeoutError {
      logger.i('[PnP] WiFi write not answered within the window — the router '
          'is asked once it is reachable again');
      return PnpWifiWriteOutcome.unanswered;
    }
  }

  /// Polls until the router answers and reads back [write], or the save
  /// deadline — counted from the write, [sinceWrite] — runs out.
  Future<_PollResult> _pollUntilApplied(
    PnpWifiWrite write,
    Stopwatch sinceWrite,
  ) async {
    final interval = ref.read(pnpReconnectPollIntervalProvider);
    final deadline = ref.read(pnpSaveDeadlineProvider);
    var last = _PollResult.unreachable;
    while (true) {
      if (await _routerIsBack()) {
        if (await _isWifiApplied(write)) return _PollResult.applied;
        last = _PollResult.notApplied;
      } else {
        last = _PollResult.unreachable;
      }
      if (sinceWrite.elapsed + interval > deadline) return last;
      await Future<void>.delayed(interval);
    }
  }

  /// [PnpService.isWifiApplied], with a failed read as "not yet": the router
  /// that just answered a poll can still drop the next request while its WiFi
  /// settles.
  Future<bool> _isWifiApplied(PnpWifiWrite write) async {
    try {
      return await _svc.isWifiApplied(write);
    } on ServiceError catch (e) {
      logger.d('[PnP] could not read the WiFi back yet: $e');
      return false;
    }
  }

  /// One attempt to reach the router again: re-login, then read the serial.
  ///
  /// A different serial is not "back" — the browser has joined some other
  /// router. Every failure is a "not yet" rather than an error, so the caller
  /// can keep trying.
  Future<bool> _routerIsBack() async {
    try {
      // Re-login (WASM state lost during WiFi change)
      // Its outcome is not ours to act on: a router still coming back fails,
      // and the read below is what says whether it is back (#1666).
      await ref.read(uspAuthCoordinatorProvider).restoreSession();
      final sn = await _svc.checkRouterIsBack();
      final expectedSn = state.serialNumber;
      if (expectedSn != null && expectedSn.isNotEmpty && sn != expectedSn) {
        logger.w('[PnP] Serial number mismatch: expected=$expectedSn, got=$sn');
        return false;
      }
      logger.i('[PnP] Router reconnected, SN=$sn');
      return true;
    } catch (e) {
      // One `catch`, not `on ServiceError`: the re-login is the auth
      // coordinator's, not a service's, so what it throws while the browser is
      // still off the network is not typed — and every failure here, typed or
      // not, means the same "not back yet".
      logger.d('[PnP] router not reachable yet: $e');
      return false;
    }
  }

  /// With the WiFi written and the router reachable: acknowledge setup, mark
  /// the drafts saved, then open Your Network.
  ///
  /// The drafts are marked saved only here, once the write is known to have
  /// landed: a save that comes back to the form — refused, never applied, or
  /// lost across the reconnect — leaves them holding the edits to send again.
  ///
  /// The completion screen's credentials are built here, from the write, and
  /// carried by Your Network to the firmware stage: after a flash there may be
  /// no session left to build them from (REQ-B4).
  ///
  /// The app-wide Wi-Fi cache is dropped here too. Wi-Fi Settings and the
  /// dashboard's Wi-Fi cards read the router's Wi-Fi from [wifiDataProvider],
  /// and nothing pushes an SSID change to it — no subscription covers
  /// `Device.WiFi.SSID.` — so after a rename it kept the old name until a
  /// reload (#1910 retest, #1511 handover note). Here rather than right after
  /// the SET: this point is reached only once the write has landed and the
  /// router answers, and a read taken while the radios restart is not to be
  /// trusted (#1499). Wi-Fi Settings does the same after its own save.
  Future<void> _finishSave(PnpWifiWrite write) async {
    ref.invalidate(wifiDataProvider);
    await _acknowledgeSetup();
    state = state.copyWith(phase: const WizardSaved());
    for (final id in state.plan?.settingStepIds ?? const <String>[]) {
      final draft = ref.read(pnpSettingStep(id).draft);
      // A step whose own write failed goes back to what the router held
      // rather than being called saved: Your Network says it was not saved,
      // and has no Back to it, so nothing edits it again. Either way the
      // draft ends clean, which is what lets the user leave the wizard
      // without the route's unsaved-changes question.
      if (state.stepsNotSaved.contains(id)) {
        draft.revert();
      } else {
        draft.markAsSaved();
      }
    }
    _enterYourNetwork(WizardWifiReady.fromWrite(write));
  }

  /// Opens Your Network, after the commit (#1511 P5): the shell navigates to
  /// its step when the flow enters this phase (`pnpFlowDestination`).
  void _enterYourNetwork(WizardWifiReady ready) =>
      state = state.copyWith(phase: WizardYourNetwork(ready: ready));

  /// Your Network's Done: the user has added the nodes they want, so offer the
  /// router a newer firmware and finish on the completion screen (D6).
  ///
  /// Anywhere but Your Network this does nothing — the stage must run once, and
  /// a second tap while it runs is not a second stage.
  Future<void> finishWizard() async {
    final phase = state.phase;
    if (phase is! WizardYourNetwork) return;
    await _checkFirmware(phase.ready);
  }

  /// Acknowledge PnP completion and save serial number.
  ///
  /// After the router is reachable again, because the acknowledge is a USP
  /// OPERATE and would otherwise be sent into the WiFi restart.
  ///
  /// The pair is [acknowledgeSetupFinished], shared with troubleshooting's
  /// ending. Here what it throws — only `saveSelectedNetwork` can — propagates,
  /// so the user stays on the form to retry; the ending swallows it.
  Future<void> _acknowledgeSetup() async {
    logger
        .d('[PnP] Saving setup completion, serialNumber=${state.serialNumber}');
    final serialNumber = state.serialNumber;
    if (serialNumber == null) return;
    await acknowledgeSetupFinished(ref, serialNumber);
  }

  /// Back to the form with [error] for the shell to show.
  ///
  /// The drafts still hold what was typed and the URL still names the step Save
  /// was pressed on, so nothing else has to be carried back.
  ///
  /// A write found not to have landed comes here with a bare [UnexpectedError]:
  /// the alternative is a completion screen naming a network the router is not
  /// broadcasting. No `detail` on it — `localizeServiceError` shows an
  /// [UnexpectedError]'s detail verbatim, which would put an English sentence in
  /// front of every locale. The reason is in the log.
  void _returnToForm(ServiceError error) {
    state = state.copyWith(phase: WizardConfiguring(saveError: error));
  }

  // ─── Reconnection ────────────────────────────────────────

  /// The reconnect step's Next: the user says they have joined the network, so
  /// try the router again with exponential backoff (2, 4, 8, 16, 32 s), then
  /// finish the save as [saveChanges] would have — into Your Network.
  Future<void> testReconnect() async {
    final phase = state.phase;
    if (phase is! WizardNeedsReconnect) return;
    try {
      await _reconnect(phase);
    } catch (e, stack) {
      // Constitution §13.4.3: the reconnecting screen has no button, so what
      // `_reconnect` lets escape goes back to the form, as a failed save does.
      _returnToForm(_typed('Reconnect', e, stack));
    }
  }

  /// [testReconnect]'s attempts, from [phase] — the reconnect step it left.
  ///
  /// **One read-back is not enough to call the write lost** (#1816 review).
  /// Right after a Wi-Fi reload the router's first GET can come back empty or
  /// with the wrong table (#1499), and a read can fail outright while its Wi-Fi
  /// settles. So an attempt that reaches the router but does not see the write
  /// is a "not yet", as it is in the save's own poll ([_pollUntilApplied]):
  /// only when the attempts run out with the router answering and never on the
  /// new settings does the user go back to the form — where Save would send a
  /// second SET and restart every radio again.
  Future<void> _reconnect(WizardNeedsReconnect phase) async {
    const maxAttempts = 5;
    final backoff = ref.read(pnpReconnectBackoffProvider);
    var last = _PollResult.unreachable;

    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      state = state.copyWith(
        phase: WizardTestingReconnect(
          attemptCount: attempt,
          maxAttempts: maxAttempts,
        ),
      );
      await Future.delayed(backoff(attempt));
      if (!await _routerIsBack()) {
        last = _PollResult.unreachable;
        continue;
      }

      final write = phase.write;
      if (write == null) {
        // Only the demo launcher builds this phase without a write.
        state = state.copyWith(phase: const WizardSaved());
        _enterYourNetwork(
          WizardWifiReady(ssid: phase.newSsid, password: phase.newPassword),
        );
        return;
      }
      if (phase.writeUnanswered && !await _isWifiApplied(write)) {
        // Reached the router, but it does not show the write yet — see above.
        logger.d('[PnP] router is back but not on the new WiFi yet '
            '(attempt $attempt of $maxAttempts)');
        last = _PollResult.notApplied;
        continue;
      }
      try {
        await _finishSave(write);
      } on ServiceError catch (e) {
        logger.e('[PnP] Save failed after the router came back: $e');
        _returnToForm(e);
      }
      return;
    }

    if (last == _PollResult.notApplied) {
      // The router answered and never showed the new settings: the write was
      // lost, not merely its answer. The form is where it is resent from.
      logger.w('[PnP] WiFi write did not land — back to the form');
      _returnToForm(const UnexpectedError());
      return;
    }
    // The router is still away — back to the step, which keeps what the next
    // Next still has to verify.
    state = state.copyWith(phase: phase);
  }

  // ─── Firmware Stage ──────────────────────────────────────

  /// Offer the router a newer firmware before setup finishes, and finish setup
  /// either way.
  ///
  /// **A flow stage, not a form step (REQ-B0).** It runs after `saveWifi` has been
  /// committed and after Your Network — from [finishWizard], that step's Done
  /// (#1511 P5, D6): one reboot of the whole mesh at the end, after any nodes
  /// have joined — so the plan's step count is untouched by any of this. A user
  /// who reaches here has a configured router whatever happens next, which is
  /// what lets every failure below end in [WizardWifiReady].
  ///
  /// **Every exit is [WizardWifiReady] (REQ-B3).** A read that throws, a router
  /// with no `ota` row, a check that finds nothing, a fifteen-second wait with no
  /// answer, an install that is refused — all of them log and finish setup. The
  /// firmware update is the bonus; a configured network is the requirement.
  ///
  /// **The reboot belongs to the recovery framework, and only to it (REQ-B5).**
  /// PnP has its own reconnect — [testReconnect], with exponential backoff and
  /// `uspAuthCoordinator.restoreSession` — and it is **not** involved here. The two
  /// are sequential by construction: the reconnect ends in Your Network, and only
  /// Your Network's Done enters this method. So the
  /// flash's reboot is waited out by the firmware notifier's OTA run, through
  /// [appConnectionStateProvider], which is the path that also parks the SSE
  /// channel and checks the serial fingerprint on the way back. Two reconnect
  /// loops on one reboot would race for the same WASM session; there is exactly
  /// one in flight, and `pnp_notifier_test.dart` asserts it by counting calls on
  /// the other one.
  ///
  /// **No `verify()`, deliberately.** The dashboard's firmware page ends a flash by
  /// confirming the bank flip and reporting a failure card if it does not add up.
  /// PnP has nowhere to put that: its next screen is the WiFi credentials, and a
  /// verification that failed for a benign reason — a slow TR-181 table, a router
  /// that published no `Version` — would paint "Update Failed" over a setup that
  /// worked. Reporting on an update belongs to the page that exists for it.
  Future<void> _checkFirmware(WizardWifiReady ready) async {
    // REQ-B4 is satisfied by `ready` itself outliving the reboot, and it is built
    // before the stage — by the caller, from the write — for the reason a persisted
    // copy used to be written here: after the flash is dispatched there may be no
    // session left to build it from. What the router reboot cannot touch is this object: it is a router
    // restart, not a page reload, so the container is still the same one, and
    // `pnpProvider` — `autoDispose` since #1511 P3 — is still alive because
    // `PnpFlowShell` is still on screen watching it: the wizard is locked for the
    // whole stage (`_pnpWizardExitGuard`), so nothing can take the user out of
    // the shell while the router is away. Before #1511 P3 it was the provider not
    // being `autoDispose` that kept it; verified on hardware 2026-09-16 — `..15 →
    // ..16` from PnP, and the completion screen showed the SSID and passphrase
    // that had just been configured.
    state = state.copyWith(phase: const WizardCheckingFirmware());

    // Everything from here to the `finally` is inside the try, not just
    // `_runFirmwareStage`. REQ-B3's acceptance criterion is that setup completes
    // whatever the router does, and a narrower try only covers the throw the
    // requirement happens to name: with the `ref.listen`, the `ref.read` and the
    // cleanup outside it, a throw from any of those would escape into the caller.
    // Since #1511 P5 that is `finishWizard()` alone, which has no catch, so the
    // user would be left on the checking spinner with no way out — the dead end
    // §13.4.3 forbids. (It used to be the save and the reconnect, whose catches
    // reverted to the form or ran the stage a second time.) So the landing is set
    // in the `finally` and there is exactly one way out of this method.
    ProviderSubscription<FirmwareUpdateState>? keepAlive;
    try {
      // `firmwareUpdateNotifierProvider` is `autoDispose` and `ref.read` registers
      // no dependency, so between two awaits here the notifier holding the phase
      // this stage is driving can be disposed and rebuilt at `idle` — losing the
      // progress mid-flash, with nothing watching it yet because the view only
      // starts watching when the phase below is published. A listener whose
      // callback does nothing is the keep-alive: what it is for is the
      // subscription, not the notifications.
      //
      // Kept through #1511 P3 on purpose: the shell keeps *this* flow alive, not
      // the firmware page's notifier, and PnP's view only watches that one while
      // `WizardUpdatingFirmware` is on screen — the check before it runs with
      // nothing else holding it.
      keepAlive = ref.listen(firmwareUpdateNotifierProvider, (_, __) {});
      final firmware = ref.read(firmwareUpdateNotifierProvider.notifier);
      try {
        await _runFirmwareStage(firmware);
      } finally {
        // The shared notifier must not be left carrying this stage's outcome.
        // `_firmwareExitGuard` in `route_usp_dashboard.dart` silently vetoes the
        // back arrow on `isUpdating`, so a phase left set here would follow the
        // user to the firmware page and trap them there — and a `failed` left set
        // would show them "Update Failed" for an attempt PnP deliberately never
        // reported, with a Try Again that re-dispatches it.
        //
        // **Unconditional, not `if (isUpdating)`.** That flag excludes `failed`
        // and `done` by definition, which are two of the three states this stage
        // can leave behind; and sampling it once, here, samples it at the one
        // moment a check abandoned by `.timeout()` has not resolved yet. `cancel()`
        // is idempotent — it resets to a clean state keeping the banks, and every
        // operation clears its own `_cancelRequested` on entry, so this cannot
        // poison a later update the user starts themselves.
        firmware.cancel();
      }
    } catch (e, stack) {
      // One `catch`, not `on ServiceError`, because `.timeout()` below throws a
      // bare `TimeoutException`, which is not a `ServiceError` and means the same
      // thing here as any other failure. (The mutation lock's own timeout is a
      // `TimeoutError` since #1831.) Anything else too, by constitution §13.4.3:
      // the checking and updating screens have no button, and this stage's
      // failure phase is the completion screen (REQ-B3).
      logger.w(
          '[PnP] the firmware stage did not complete — finishing setup '
          'without an update',
          error: e,
          stackTrace: stack);
    } finally {
      keepAlive?.close();
      // REQ-B3, structurally: the credentials screen is the landing for every
      // outcome — no update, no internet, a timeout, a throw, a flash that worked.
      //
      // The value just computed, **not** a read-back of the store. Reading back
      // would put the durable copy on the live path, which is why it was written
      // that way first — but `store()` swallows its failures by design and so does
      // `clear()`, so a snapshot from an earlier setup run can still be in the
      // keystore when this run's write silently fails. The read would then find it,
      // be non-null, and render a *previous* network's SSID and passphrase into
      // this screen's QR code. The in-memory value is the authority; the stored one
      // exists for a restore after a page reload.
      state = state.copyWith(phase: ready);
    }
  }

  /// The four branches REQ-B1 names, in the order the router answers them.
  ///
  /// Returns normally for all three "nothing to do" outcomes; the caller finishes
  /// setup on every path including a throw.
  ///
  /// **The check is dispatched rather than `Available` being read.** Branch 3 in the
  /// requirement is `Available=false`, and read on its own that would make this
  /// feature dead on the router it is for: the router reports `Status=NoImage` with
  /// `Available=false` both when a check has just found nothing *and* when no check
  /// has ever run, which is the state of a factory-fresh router at first
  /// connection. So `checkForUpdate()` is what makes the field mean anything, and it
  /// already answers all four branches — no `ota` row and "an update is already
  /// running" both come back as `notChecked`, which is why they share an arm here.
  Future<void> _runFirmwareStage(FirmwareUpdateNotifier firmware) async {
    // One deadline over the whole stage up to the dispatch, not per request: the
    // image-table read, the Operate and the check's own polling are all inside it.
    final check = await firmware
        .checkForUpdate()
        .timeout(ref.read(pnpFirmwareCheckDeadlineProvider));

    if (!check.isUpdateAvailable) {
      // Branches 2 and 3. Logged at info and **not** recorded as an error: a
      // router with no fwup stack is an OEM build, which is a permanent property
      // of the device rather than a fault, and "checked, found nothing" is the
      // ordinary answer.
      logger.i('[PnP] no firmware update to install '
          '(${check.verdict.name}) — finishing setup');
      return;
    }

    // `hasError` before `valueOrNull`: Riverpod attaches the previous value to an
    // `AsyncError` whether asked to or not, so reading the value first would
    // dispatch an install against a row from a read that has since failed.
    final banks = ref.read(firmwareBanksDataProvider);
    final ota = banks.hasError ? null : banks.valueOrNull?.otaInstance;
    if (ota == null) {
      // Only reachable if the row disappeared between the check and this read —
      // `checkForUpdate()` could not have returned `updateAvailable` without it.
      logger.w('[PnP] an update was found but the ota row is no longer '
          'readable — finishing setup');
      return;
    }

    // Branch 4, and the one that locks the flow (REQ-B2). Published before the
    // dispatch so the progress card is on screen for the seconds the router spends
    // deciding, and so the route guard is closed before anything is committed.
    state = state.copyWith(
      phase: WizardUpdatingFirmware(version: check.version),
    );

    // The firmware page's own OTA run (#1997), not a sequence of its steps: the
    // dispatch, the watch, and the reboot wait through the recovery framework.
    //
    // **No recovery dialog**, unlike the firmware page: PnP is already a full-screen
    // flow, and REQ-B0 asks for the firmware stage to be one too — a modal over it
    // would put a second "waiting for the router" surface on top of the one the
    // wizard is showing. The dialog belongs to the firmware pages, which put it up
    // off the phase; this view does not.
    //
    // **And no `verify()`**, on purpose: the credentials screen is the landing for
    // every outcome (REQ-B3), and the `finally` above discards this notifier's state
    // with `cancel()`, so a verify here would be seconds of reads for an answer
    // nobody reads.
    //
    // A deadline, because the credentials are what a user with an unreachable router
    // needs and they are on the next screen. One that runs out leaves the connection
    // waiting on purpose: the probe loop is still what will notice the router return.
    final result = await firmware.runOtaInstall(
      otaInstance: ota.instance,
      rebootDeadline: ref.read(pnpFirmwareRebootDeadlineProvider),
      verifyAfterReboot: false,
    );
    if (!result.isFlashing) {
      // `flashing` is the only verdict with a reboot behind it. `noUpdateFound`
      // means mode 2 checked again and found nothing — it checks before it
      // downloads, so an accepted dispatch can still come back empty — and the
      // failed verdicts have already failed the phase.
      logger.i('[PnP] the router did not start an install '
          '(${result.verdict.name}) — finishing setup');
    }
  }

  // ─── Demo ─────────────────────────────────────────────────

  /// Demo only: enter the steps on [router] without asking the router, the way
  /// the wizard does once its read comes back. `DemoPnpNotifier` starts the
  /// launcher's "WiFi Wizard" run with it.
  ///
  /// No step with a read of its own: there is no router to read.
  void setDemoWizard(PnpWizardData router) =>
      _enterSteps(router, const [], offRouter: {
        for (final step in kPnpSettingSteps)
          if (step.read != null) step.id,
      });

  /// Demo only: directly set phase for UI testing — `DemoPnpNotifier` starts a
  /// run at the phase the demo launcher picked with it. Tests use it to pin a
  /// phase too.
  void setDemoPhase(PnpPhase phase) {
    state = state.copyWith(phase: phase);
  }
}

/// Where polling for the router after an unanswered WiFi write ended up.
enum _PollResult { applied, notApplied, unreachable }
