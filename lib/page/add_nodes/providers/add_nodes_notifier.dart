import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/_shared/utils/mesh_node_identity.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_own_session.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_ui_models.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_own_sessions_provider.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/add_nodes/services/add_nodes_own_sessions_service.dart';
import 'package:privacy_gui/page/add_nodes/services/add_nodes_service.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';

// ---------------------------------------------------------------------------
// Timing
// ---------------------------------------------------------------------------

/// How often and how long the flow reads the router.
///
/// A provider so a test can shorten every wait instead of sitting through it.
class AddNodesTimings {
  /// Between two reads of the session, and of DataElements while joining.
  ///
  /// Not the effective cadence. A generated `fetch` goes through the request
  /// throttler's 5 s completed-GET cache and cannot ask for a fresh read, so two
  /// reads inside 5 s return the same answer (#1572). That costs at most 5 s of
  /// latency on a phase that lasts tens of seconds; a cache hit is no bridge
  /// traffic, and the first tick after the entry expires reads the router again.
  /// `Start()` itself empties the cache, so the first read after it is fresh.
  final Duration pollInterval;

  /// How long a session may run per node it found, before the flow stops it
  /// (#1738). The limit is this times the nodes found, at least one, from the
  /// moment `Start()` answered, and it grows as the session reports more.
  ///
  /// Six minutes. Nodes are onboarded one after another, and on 2026-10-28 a
  /// node that failed took about four, measured from the controller's log: a
  /// BLE connect (~30 s), the previous node's WPS walk window (85–97 s, every
  /// node after the first) and WPS-PBC itself (120 s). The same log shows BLE
  /// connect and onboard-command retries that can add ~2.5 minutes more; those
  /// are read off the log, not measured. A fixed ten minutes, the figure before
  /// this, cut the third of three failing nodes off 65 s into its WPS window.
  ///
  /// No overall cap: the page is exempt from the idle logout, and Cancel is
  /// offered throughout. The firmware lets a new request override a session
  /// older than 300 s, which is a wedge-breaker, not a bound on a real one.
  final Duration perNodeLimit;

  /// How long after the session ends the flow waits for its nodes to appear in
  /// DataElements.
  ///
  /// Three minutes. The firmware keeps correcting late joiners for
  /// `late_join_tail` (120 s on the bench) after the session ends, and one node
  /// appeared about 30 s after `Complete` on the bench; the longest recorded,
  /// after a session that timed out, was about six minutes, which the page
  /// covers by saying the node may still come online rather than by waiting.
  final Duration joinLimit;

  /// How long a `Scan()` session may run before the flow stops it (#2012).
  ///
  /// One minute. The bench scan listed its node in about 18 s
  /// (`ble_onboarding.yaml`, 2.0.3.26100921); a scan lists and connects to
  /// nothing, so it has no per-node stages to wait out.
  final Duration scanLimit;

  /// How long the page reads a session this tab stopped, waiting for it to end
  /// (#2072), before it calls the session busy as it would anyone's.
  ///
  /// Three minutes. A stop while scanning first read `Complete` 18–24 s after
  /// `Stop()` answered (FW 2.0.3, #1738 P5). A stop while a node is being
  /// added has not been measured: the controller checks for it between its
  /// polls of a WPS wait (`onboard_pbc_wait`, up to 120 s) and leaves an
  /// exchange already under way to finish, so this allows for one whole wait
  /// and more.
  final Duration stopWaitLimit;

  const AddNodesTimings({
    this.pollInterval = const Duration(seconds: 2),
    this.perNodeLimit = const Duration(minutes: 6),
    this.joinLimit = const Duration(minutes: 3),
    this.scanLimit = const Duration(minutes: 1),
    this.stopWaitLimit = const Duration(minutes: 3),
  });

  /// The session limit for a session that has found [nodesFound] nodes.
  Duration sessionLimitFor(int nodesFound) =>
      perNodeLimit * (nodesFound < 1 ? 1 : nodesFound);
}

final addNodesTimingsProvider =
    Provider<AddNodesTimings>((ref) => const AddNodesTimings());

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

/// The add-nodes flow, per [AddNodesEntry]. Page-scoped: it holds one run and is
/// discarded when the page closes, which stops a session the page started.
final addNodesProvider = AutoDisposeNotifierProviderFamily<AddNodesNotifier,
    AddNodesState, AddNodesEntry>(
  AddNodesNotifier.new,
);

// ---------------------------------------------------------------------------
// Notifier
// ---------------------------------------------------------------------------

/// Adds unconfigured nodes to the mesh, and follows each one until the
/// controller lists it.
///
/// How it starts is the [AddNodesEntry]'s. PnP onboards every node in range
/// with [start]. The topology [scan]s, lets the user pick, and onboards only the
/// picked nodes with [addSelected] (#2012), so it never sends a `Start()`
/// without a list. Everything after the `Start()` is shared.
///
/// The session runs on the router; this polls it. Three things the router's
/// answers do not settle on their own, and which this class is for:
///
/// * **Whose session it is.** `Status` and `Result` describe the router's last
///   session, whoever started it. The session counter read right after this
///   flow's `Start()` is this flow's; any other value means someone else's
///   session replaced it. The counter outlives the page in
///   [addNodesOwnSessionsProvider], so a page opened on a session this tab
///   started — one being stopped, or one still running after a reload — knows
///   it for its own (#2072).
/// * **When a node has joined.** `Success` is the Wi-Fi verdict. A node is a
///   mesh node once DataElements lists it with a backhaul link, which can lag
///   the session's end — and a node the session gave up on can join anyway.
/// * **Leaving.** A session keeps running after the page that started it is
///   gone, so leaving stops it.
class AddNodesNotifier
    extends AutoDisposeFamilyNotifier<AddNodesState, AddNodesEntry> {
  static const _tag = '[AddNodes]';

  /// Bumped by every run and by dispose. A loop compares it after each await and
  /// stops when it no longer matches, so a superseded loop never publishes.
  int _generation = 0;

  bool _disposed = false;

  /// The last `Start()` this flow sent, or null before the first.
  _StartRun? _run;

  @override
  AddNodesState build(AddNodesEntry entry) {
    ref.onDispose(() {
      _disposed = true;
      _generation++;
      final run = _run;
      if (run == null) return;
      // By ownership, not by phase: a session that has ended, or that another
      // one replaced, is not this flow's to stop whatever the page last showed.
      if (run.owns) {
        _stopOnLeave(run);
      } else if (state.phase == AddNodesPhase.starting) {
        // Left while Start() was on its way.
        run.stopWhenStarted = true;
      }
    });
    // After build returns: the read publishes into `state`, which does not exist
    // until it has.
    final generation = ++_generation;
    Future.microtask(() => _check(generation));
    return const AddNodesState();
  }

  // ---------------------------------------------------------------------------
  // Entry
  // ---------------------------------------------------------------------------

  /// Reads the router's session again, as on entry: after a failed read, or to
  /// see whether a session someone else started has ended.
  Future<void> recheck() async {
    if (state.isRunning || state.phase == AddNodesPhase.checking) return;
    final generation = ++_generation;
    _publish(generation, const AddNodesState());
    await _check(generation);
  }

  Future<void> _check(int generation) async {
    if (!_current(generation)) return;
    final OnboardingSessionUIModel session;
    try {
      session = await ref.read(addNodesServiceProvider).fetchSession();
    } on ServiceError catch (e) {
      logger.w('$_tag reading the session on entry failed', error: e);
      _publish(
          generation, AddNodesState(phase: AddNodesPhase.loadFailed, error: e));
      return;
    }
    final own = session.isRunning
        ? ref.read(addNodesOwnSessionsProvider.notifier).find(session.session)
        : null;
    if (own == null) {
      _publish(generation, AddNodesState(phase: _entryPhase(session)));
      return;
    }
    if (own.stopped) {
      logger.i('$_tag session ${own.session} is ours and winding down from '
          'our Stop()');
      _publish(generation, const AddNodesState(phase: AddNodesPhase.stopping));
      await _awaitStopped(generation, own.session);
      return;
    }
    await _followAgain(generation, own);
  }

  /// Follows [own] again, unless this page cannot or another tab already does:
  ///
  /// * A `Scan()` lists nodes for the topology to pick from; PnP has nothing
  ///   to do with the list, so its page treats the scan as anyone's.
  /// * A tab the browser duplicated reads the sessions of the tab it was copied
  ///   from as its own (#2072). The original answers while it follows one, so
  ///   the copy calls the session busy rather than take it over — and stop it
  ///   when it is left. A reloaded tab's page is gone, and nobody answers.
  Future<void> _followAgain(int generation, AddNodesOwnSession own) async {
    if (own.isScan && arg != AddNodesEntry.topology) {
      logger.i('$_tag session ${own.session} is our scan, which this page '
          'cannot pick from; calling it busy');
      _publish(generation, const AddNodesState(phase: AddNodesPhase.busy));
      return;
    }
    final elsewhere = await ref
        .read(addNodesOwnSessionsServiceProvider)
        .anotherTabFollows(own.session);
    if (!_current(generation)) return;
    if (elsewhere) {
      logger.i('$_tag another tab follows session ${own.session}; calling it '
          'busy');
      _publish(generation, const AddNodesState(phase: AddNodesPhase.busy));
      return;
    }
    await _resume(generation, own);
  }

  /// Reads the session this tab stopped, numbered [session], until it ends or
  /// another replaces it, then offers what an entry read of it would.
  Future<void> _awaitStopped(int generation, int session) async {
    final timings = ref.read(addNodesTimingsProvider);
    final giveUpAt = clock.now().add(timings.stopWaitLimit);
    while (_current(generation)) {
      if (!clock.now().isBefore(giveUpAt)) {
        logger.w('$_tag session $session still runs '
            '${timings.stopWaitLimit} after we stopped it; calling it busy');
        _publish(generation, const AddNodesState(phase: AddNodesPhase.busy));
        return;
      }
      await Future<void>.delayed(timings.pollInterval);
      if (!_current(generation)) return;
      final OnboardingSessionUIModel read;
      try {
        read = await ref.read(addNodesServiceProvider).fetchSession();
      } on ServiceError catch (e) {
        // The limit above bounds a router that stays unreachable.
        logger.w('$_tag reading the stopping session failed; reading again',
            error: e);
        continue;
      }
      if (!_current(generation)) return;
      if (read.isRunning && read.session == session) {
        // The tab notes a stop as it sends it, and takes the note back if
        // the stop fails — which can be after this page opened on it.
        final own =
            ref.read(addNodesOwnSessionsProvider.notifier).find(session);
        if (own != null && !own.stopped) {
          logger.i('$_tag our Stop() of session $session failed; following '
              'it again');
          await _followAgain(generation, own);
          return;
        }
        continue;
      }
      _publish(generation, AddNodesState(phase: _entryPhase(read)));
      return;
    }
  }

  /// Follows [own] again, as the page that started it would have: it was still
  /// running when the page opened, and this tab never stopped it — the tab was
  /// reloaded, or its `Stop()` failed.
  ///
  /// Its limit counts from now. When it started is not known here, and the
  /// moment the page follows it again is the one moment that is: that bounds
  /// the wait, and never cuts it shorter than a page that never left would
  /// have.
  Future<void> _resume(int generation, AddNodesOwnSession own) async {
    final AddNodesService service;
    try {
      service = ref.read(addNodesServiceProvider);
    } on ServiceError catch (e) {
      logger.w('$_tag no service to follow our session with', error: e);
      _publish(
          generation, AddNodesState(phase: AddNodesPhase.loadFailed, error: e));
      return;
    }
    final run = _StartRun(
      service,
      ref.read(uspMutationLockProvider),
      ref.read(addNodesOwnSessionsProvider.notifier),
      ref.read(addNodesOwnSessionsServiceProvider),
      isScan: own.isScan,
      targets: own.targets,
    )
      ..session = own.session
      ..owns = true;
    _run = run;
    logger.i('$_tag session ${own.session} is ours and still running; '
        'following it again');
    // A running phase from the start, before the first read lands: the page
    // offers Cancel, and leaving asks as it does for any session it runs
    // (#2071). Starting, as the page has not read the session's phase yet.
    if (own.isScan) {
      _publish(generation, const AddNodesState(phase: AddNodesPhase.scanning));
      await _followScan(generation, run);
      return;
    }
    // The nodes a Start(MACAddresses) named, as when it was sent: what the page
    // says it is connecting to, and what its progress counts (#2012, #2075).
    _publish(
        generation,
        AddNodesState(
            phase: AddNodesPhase.starting, selected: own.targets ?? const {}));
    await _follow(generation, run);
  }

  /// The phase a session read on entry offers.
  ///
  /// `Idle` is not "ready": the router reads idle also when it cannot run a
  /// session, and only `Result` says which. A *finished* session reads
  /// `Complete` with its outcome, and that is ready too — it is somebody's last
  /// run, not something in progress.
  static AddNodesPhase _entryPhase(OnboardingSessionUIModel session) {
    if (session.isRunning) return AddNodesPhase.busy;
    if (session.isUnavailable) return AddNodesPhase.unavailable;
    return AddNodesPhase.ready;
  }

  // ---------------------------------------------------------------------------
  // Run
  // ---------------------------------------------------------------------------

  /// Starts onboarding every unconfigured node in range, and follows the session
  /// to its end. PnP's only: does nothing on the topology, whose flow must not
  /// onboard a node the user did not check (#2012), or unless
  /// [AddNodesState.canStart].
  Future<void> start() async {
    if (arg != AddNodesEntry.pnp || !state.canStart) return;
    await _begin((service) => service.start(), follow: _follow);
  }

  /// Lists the unconfigured nodes in range for the user to pick from (#2012).
  /// The topology's only, and only when [AddNodesState.canScan].
  Future<void> scan() async {
    if (arg != AddNodesEntry.topology || !state.canScan) return;
    await _begin((service) => service.scan(),
        follow: _followScan, isScan: true);
  }

  /// Checks [bleMacAddress] in the list, or unchecks it, while picking.
  void toggle(String bleMacAddress) {
    if (!state.canToggle(bleMacAddress)) return;
    final selected = Set<String>.of(state.selected);
    if (!selected.remove(bleMacAddress)) selected.add(bleMacAddress);
    state = state.copyWith(selected: selected);
  }

  /// Onboards the checked nodes, and follows the session as [start] does
  /// (#2012). Only when [AddNodesState.canAdd].
  Future<void> addSelected() async {
    if (arg != AddNodesEntry.topology || !state.canAdd) return;
    final targets = Set<String>.of(state.selected);
    await _begin((service) => service.startSelected(targets),
        follow: _follow, targets: targets);
  }

  /// Sends one `Start()` or `Scan()` [request] and hands its session to
  /// [follow]. [targets] are the BLE MACs a `Start(MACAddresses)` named.
  Future<void> _begin(
    Future<OnboardingStartResult> Function(AddNodesService service) request, {
    required Future<void> Function(int generation, _StartRun run) follow,
    Set<String>? targets,
    bool isScan = false,
  }) async {
    final generation = ++_generation;

    final AddNodesService service;
    try {
      service = ref.read(addNodesServiceProvider);
    } on ServiceError catch (e) {
      logger.w('$_tag no service to start a session with', error: e);
      _publish(
          generation, AddNodesState(phase: AddNodesPhase.failed, error: e));
      return;
    }
    final run = _StartRun(
      service,
      ref.read(uspMutationLockProvider),
      ref.read(addNodesOwnSessionsProvider.notifier),
      ref.read(addNodesOwnSessionsServiceProvider),
      isScan: isScan,
      targets: targets,
    );
    _run = run;

    // The nodes a Start(MACAddresses) named stay in the state through the run:
    // they are what the page says it is connecting to (#2012).
    _publish(
        generation,
        AddNodesState(
            phase: AddNodesPhase.starting, selected: targets ?? const {}));

    final OnboardingStartResult? started;
    try {
      // The lock is around the command only. A session runs for minutes, past
      // the lock's 30 s timeout, and holding it would block every other write in
      // the app; the reads below need no lock.
      //
      // Another write can hold the lock, so this can wait before Start() goes
      // out; leaving in that wait sends nothing at all. Null: not sent.
      started = await run.lock
          .withLock(() async => run.stopWhenStarted ? null : request(service));
    } on ServiceError catch (e) {
      // A `TimeoutError` here is the lock's (#1831), and it means Start()
      // itself did not answer: the lock's timeout covers the command it holds,
      // and a wait for the lock that runs out force-releases it rather than
      // throwing. So the router may have started a session. No Stop() for it:
      // with no answer it cannot be told from a session the pairing button
      // started. One of ours that nobody follows is left to end on its own —
      // how long that takes on the firmware has not been measured.
      logger.w('$_tag the request failed', error: e);
      _publish(
          generation, AddNodesState(phase: AddNodesPhase.failed, error: e));
      return;
    }

    if (started == OnboardingStartResult.started) {
      run.owns = true;
      if (run.stopWhenStarted) {
        // Left while Start() was on its way. The session is ours and nobody
        // is following it.
        logger.i('$_tag Start() answered after the page closed; stopping the '
            'session');
        await _stop(run);
        return;
      }
    }

    switch (started) {
      case null:
        // Left before it went out.
        logger.i('$_tag the page closed before Start() was sent; sent nothing');
      case OnboardingStartResult.started:
        await follow(generation, run);
      case OnboardingStartResult.busy:
        _publish(generation, const AddNodesState(phase: AddNodesPhase.busy));
      case OnboardingStartResult.unsupportedRole:
      case OnboardingStartResult.backendUnavailable:
        _publish(
            generation, const AddNodesState(phase: AddNodesPhase.unavailable));
    }
  }

  /// Polls this flow's session until it ends, then follows its nodes into
  /// DataElements.
  Future<void> _follow(int generation, _StartRun run) async {
    final service = run.service;
    final timings = ref.read(addNodesTimingsProvider);
    // The limit grows with the nodes the session reports (#1738); found is read
    // as the larger of the counter and the table, which can disagree.
    final startedAt = clock.now();
    var nodesFound = 0;
    // Known already for a session followed again (#2072).
    int? ownSession = run.session;
    var isFirstRead = true;

    while (_current(generation)) {
      if (!isFirstRead) {
        final limit = timings.sessionLimitFor(nodesFound);
        if (!clock.now().isBefore(startedAt.add(limit))) {
          logger.w('$_tag the session ran past $limit for $nodesFound '
              'node(s); stopping it');
          await _endAtLimit(generation, run);
          return;
        }
        await Future<void>.delayed(timings.pollInterval);
        if (!_current(generation)) return;
      }
      isFirstRead = false;

      final OnboardingSessionUIModel session;
      try {
        session = await service.fetchSession();
      } on ServiceError catch (e) {
        // The session goes on without us; one lost read is not its end. The
        // deadline above bounds a router that stays unreachable.
        logger.w('$_tag reading the session failed; reading again', error: e);
        continue;
      }
      if (!_current(generation)) return;

      // The read straight after Start() is this flow's session: the firmware
      // writes the counter before it answers Started.
      if (ownSession == null) {
        ownSession = session.session;
        run.remember(ownSession);
      }
      if (session.session != ownSession) {
        logger.w('$_tag session ${session.session} replaced ours '
            '($ownSession); stopping following it');
        run.owns = false;
        if (arg == AddNodesEntry.topology) {
          // A node this session onboarded joins all the same, so it is looked
          // for rather than called failed (#2012). PnP keeps its behaviour.
          await _awaitJoin(
              generation, service, state.copyWith(clearSessionResult: true));
          return;
        }
        _publish(
            generation,
            state.copyWith(
                phase: AddNodesPhase.failed, clearSessionResult: true));
        return;
      }
      final nodes = _withKnownModels(_ownNodes(session, run), run);
      // A targeted session's limit is the nodes it was asked for: its table can
      // also hold the scan's other rows, marked NotTargeted (#2012).
      final reported = run.targets?.length ??
          (session.devicesFound > nodes.length
              ? session.devicesFound
              : nodes.length);
      if (reported > nodesFound) nodesFound = reported;

      switch (session.status) {
        case OnboardingSessionStatus.idle:
          // Only a cancel elsewhere — another client's Stop() — puts a running
          // session back to idle.
          run.owns = false;
          _publish(
              generation,
              state.copyWith(
                  phase: AddNodesPhase.cancelled,
                  nodes: nodes,
                  sceneModel: run.sceneModel));
          return;
        case OnboardingSessionStatus.scanning:
          _publish(
              generation,
              state.copyWith(
                  phase: AddNodesPhase.searching,
                  nodes: nodes,
                  sceneModel: run.sceneModel));
        case OnboardingSessionStatus.onboarding:
          _publish(
              generation,
              state.copyWith(
                  phase: AddNodesPhase.onboarding,
                  nodes: nodes,
                  sceneModel: run.sceneModel));
        case OnboardingSessionStatus.complete:
          // Over on the router; what is left is waiting on DataElements.
          run.owns = false;
          await _finish(generation, service, session, nodes,
              sceneModel: run.sceneModel);
          return;
      }
    }
  }

  /// Polls this flow's `Scan()` session until it lists its nodes (#2012).
  ///
  /// The list is the session's node table once it reads `Complete` / `Scanned`,
  /// and only then: the table holds the last scan's rows, so rows read before
  /// this session completed can be an earlier one's.
  Future<void> _followScan(int generation, _StartRun run) async {
    final service = run.service;
    final timings = ref.read(addNodesTimingsProvider);
    final giveUpAt = clock.now().add(timings.scanLimit);
    // Known already for a scan followed again (#2072).
    int? ownSession = run.session;
    var isFirstRead = true;

    while (_current(generation)) {
      if (!isFirstRead) {
        if (!clock.now().isBefore(giveUpAt)) {
          logger.w('$_tag the scan ran past ${timings.scanLimit}; stopping it');
          await _stop(run);
          _publish(
              generation, const AddNodesState(phase: AddNodesPhase.failed));
          return;
        }
        await Future<void>.delayed(timings.pollInterval);
        if (!_current(generation)) return;
      }
      isFirstRead = false;

      final OnboardingSessionUIModel session;
      try {
        session = await service.fetchSession();
      } on ServiceError catch (e) {
        // The limit above bounds a router that stays unreachable.
        logger.w('$_tag reading the scan failed; reading again', error: e);
        continue;
      }
      if (!_current(generation)) return;

      if (ownSession == null) {
        ownSession = session.session;
        run.remember(ownSession);
      }
      if (session.session != ownSession) {
        // Another session took over; it is not this flow's to stop.
        logger.w('$_tag session ${session.session} replaced our scan '
            '($ownSession)');
        run.owns = false;
        _publish(generation, const AddNodesState(phase: AddNodesPhase.busy));
        return;
      }

      switch (session.status) {
        case OnboardingSessionStatus.idle:
          run.owns = false;
          _publish(
              generation, const AddNodesState(phase: AddNodesPhase.cancelled));
          return;
        case OnboardingSessionStatus.scanning:
        case OnboardingSessionStatus.onboarding:
          _publish(
              generation, const AddNodesState(phase: AddNodesPhase.scanning));
        case OnboardingSessionStatus.complete:
          run.owns = false;
          _publish(generation, _scanEnded(session));
          return;
      }
    }
  }

  /// The screen a finished scan leads to.
  static AddNodesState _scanEnded(OnboardingSessionUIModel session) {
    switch (session.result) {
      case OnboardingSessionResult.scanned:
        final nodes = _byStrongest([
          for (final node in session.nodes)
            if (node.bleMacAddress.isNotEmpty) node,
        ]);
        return AddNodesState(
          phase: nodes.isEmpty
              ? AddNodesPhase.noNodesFound
              : AddNodesPhase.picking,
          nodes: nodes,
        );
      case OnboardingSessionResult.noDevicesFound:
        return const AddNodesState(phase: AddNodesPhase.noNodesFound);
      case OnboardingSessionResult.cancelled:
        return const AddNodesState(phase: AddNodesPhase.cancelled);
      default:
        return AddNodesState(
            phase: AddNodesPhase.failed, sessionResult: session.result);
    }
  }

  /// Strongest signal first, a node with no reading last; MAC breaks a tie, so
  /// two reads of the same scan list it in the same order.
  static List<AddNodesNodeUIModel> _byStrongest(
          List<AddNodesNodeUIModel> nodes) =>
      [...nodes]..sort((a, b) {
          final ra = a.rssi;
          final rb = b.rssi;
          if (ra != rb) {
            if (ra == null) return 1;
            if (rb == null) return -1;
            return rb.compareTo(ra);
          }
          return a.bleMacAddress.compareTo(b.bleMacAddress);
        });

  /// [session]'s rows that are this flow's: all of them for an untargeted
  /// `Start()`, and for a `Start(MACAddresses)` exactly one per node it named
  /// (#2012). The rest of a targeted session's table was never this flow's to
  /// report: the other nodes in range, which read NotTargeted, and any row an
  /// earlier session left.
  ///
  /// A named node the router has no row for gets a pending one here, after the
  /// router's rows. The router writes a row only for a unit its scan found, so
  /// a checked node out of range has none; left out, it would drop from the
  /// result, and a run whose other nodes joined would read as all added.
  /// Pending is what it is — never reached — so its outcome is not tried.
  static List<AddNodesNodeUIModel> _ownNodes(
      OnboardingSessionUIModel session, _StartRun run) {
    final targets = run.targets;
    if (targets == null) return session.nodes;
    final wanted = {for (final mac in targets) mac.toUpperCase()};
    final rows = [
      for (final node in session.nodes)
        if (wanted.contains(node.bleMacAddress.toUpperCase())) node,
    ];
    final listed = {for (final node in rows) node.bleMacAddress.toUpperCase()};
    return [
      ...rows,
      for (final mac in targets)
        if (listed.add(mac.toUpperCase()))
          AddNodesNodeUIModel(
              bleMacAddress: mac, status: OnboardingNodeStatus.pending),
    ];
  }

  /// [nodes] with every model this run has learnt (#2120), and [run] knowing
  /// every model [nodes] tell it.
  ///
  /// A row's model fills in once the controller has read the node over BLE,
  /// and the router clears and rewrites its table when it scans again: a
  /// model once read is kept, by BLE MAC, for the rest of the session.
  static List<AddNodesNodeUIModel> _withKnownModels(
      List<AddNodesNodeUIModel> nodes, _StartRun run) {
    // A row with no BLE MAC is no node to key a model on: two of them would
    // share one.
    String? keyOf(AddNodesNodeUIModel node) =>
        node.bleMacAddress.isEmpty ? null : node.bleMacAddress.toUpperCase();
    for (final node in nodes) {
      final model = node.modelNumber;
      final key = keyOf(node);
      if (model != null && key != null) {
        run.models.putIfAbsent(key, () => model);
      }
    }
    return [
      for (final node in nodes)
        switch ((node.modelNumber, run.models[keyOf(node)])) {
          (null, final String known) => node.withModel(known),
          _ => node,
        },
    ];
  }

  /// Reads where a finished session leaves its nodes ([nodes], this flow's rows
  /// of it).
  Future<void> _finish(
    int generation,
    AddNodesService service,
    OnboardingSessionUIModel session,
    List<AddNodesNodeUIModel> nodes, {
    String? sceneModel,
  }) async {
    final result = session.result;
    // The scene model too: the read that ends the session can be the first
    // to carry a model.
    final ended = state.copyWith(
        nodes: nodes, sessionResult: result, sceneModel: sceneModel);

    switch (result) {
      case OnboardingSessionResult.cancelled:
        _publish(generation, ended.copyWith(phase: AddNodesPhase.cancelled));
        return;
      case OnboardingSessionResult.noDevicesFound:
        _publish(generation, ended.copyWith(phase: AddNodesPhase.noNodesFound));
        return;
      default:
        break;
    }
    await _awaitJoin(generation, service, ended);
  }

  /// The session ran past its limit (#1738): stop it, call the nodes it was
  /// still working on failed, and wait for the rest like a session that ended.
  ///
  /// Stopped first, so the router's rows read afterwards cannot make the app
  /// wait on a node it has given up on: the interrupted ones are taken from the
  /// last read before `Stop()`, and [AddNodesState.interruptedNodes] keeps them
  /// failed whatever the router writes next.
  Future<void> _endAtLimit(int generation, _StartRun run) async {
    final interrupted = {
      for (final node in state.nodes)
        if (node.status == OnboardingNodeStatus.connecting ||
            node.status == OnboardingNodeStatus.onboarding)
          node.bleMacAddress,
    };
    await _stop(run);
    if (!_current(generation)) return;
    await _awaitJoin(
        generation, run.service, state.copyWith(interruptedNodes: interrupted));
  }

  /// Waits for the nodes that may still join to show in DataElements, then
  /// settles on a result screen chosen by every node's outcome (#1738).
  ///
  /// The phase stays [AddNodesPhase.joining] for the whole wait, with each
  /// node's outcome on the list, so the result is shown once rather than
  /// changing as nodes arrive. Each join still refreshes the topology as it
  /// happens: leaving mid-wait disposes this before the rest arrive.
  Future<void> _awaitJoin(
    int generation,
    AddNodesService service,
    AddNodesState ended,
  ) async {
    final timings = ref.read(addNodesTimingsProvider);
    final waiting = ended.copyWith(phase: AddNodesPhase.joining);
    _publish(generation, waiting);

    // The nodes worth looking for: waiting to come online through the wait,
    // which needs an AL MAC to be found by. outcomeOf decides which.
    final awaited = [
      for (final node in waiting.nodes)
        if (waiting.outcomeFor(node) == AddNodesNodeOutcome.waitingOnline &&
            node.alMacAddress != null)
          node.alMacAddress!,
    ];

    if (awaited.isNotEmpty) {
      final giveUpAt = clock.now().add(timings.joinLimit);
      final wanted = meshNodeMacSet(awaited);
      var joined = <String>{};
      var isFirstRead = true;

      while (_current(generation)) {
        if (!isFirstRead) {
          if (!clock.now().isBefore(giveUpAt)) break;
          await Future<void>.delayed(timings.pollInterval);
          if (!_current(generation)) return;
        }
        isFirstRead = false;

        final Set<String> listed;
        try {
          listed = await service.fetchJoinedNodes(awaited);
        } on ServiceError catch (e) {
          logger.w('$_tag reading DataElements failed; reading again',
              error: e);
          continue;
        }
        if (!_current(generation)) return;

        // A union, not the latest read: a node seen once has joined, and
        // dropping out of one read — re-associating — does not undo that.
        final seen = joined.union(listed);
        if (seen.length > joined.length) {
          joined = seen;
          _publish(generation, state.copyWith(joinedNodeKeys: joined));
          // The devices provider keeps the topology it has across a device
          // refresh and re-reads DataElements behind it — but only on a Hosts
          // push, which can come before the node is in DataElements and so
          // leave it drawn as a client.
          unawaited(ref.read(devicesDataProvider.notifier).refetch());
          // After the topology's refresh, which must not wait on it.
          await _fillJoinedModels(generation, service, joined);
          if (!_current(generation)) return;
        }
        if (joined.containsAll(wanted)) break;
      }
      if (!_current(generation)) return;
      if (!joined.containsAll(wanted)) {
        logger.w('$_tag ${wanted.difference(joined).length} node(s) did not '
            'appear in DataElements within ${timings.joinLimit}');
      }
    }

    final settled = state.copyWith(phase: AddNodesPhase.failed);
    final outcomes = settled.nodes.map(settled.outcomeFor).toList();
    final added = outcomes.where((o) => o == AddNodesNodeOutcome.added).length;
    // Taken at the session's word: onboarded with no AL MAC, so no read above
    // found it and none refreshed the topology to draw it.
    if (settled.nodes.any((n) =>
        n.alMacAddress == null &&
        settled.outcomeFor(n) == AddNodesNodeOutcome.added)) {
      unawaited(ref.read(devicesDataProvider.notifier).refetch());
    }
    _publish(
      generation,
      settled.copyWith(
        // No rows at all is no node added: a session that named none.
        phase: added == 0
            ? AddNodesPhase.failed
            : added == outcomes.length
                ? AddNodesPhase.joined
                : AddNodesPhase.partial,
      ),
    );
  }

  /// Gives a node that has joined without a model the one DataElements lists
  /// (#2120), for its image (`AddNodesNodeUIModel.joinedModel`): the
  /// controller reads a node's model over BLE as it onboards it, and a node can
  /// come online without that read.
  ///
  /// Only the image depends on it, so a failed read is logged and left.
  Future<void> _fillJoinedModels(
    int generation,
    AddNodesService service,
    Set<String> joined,
  ) async {
    final missing = [
      for (final node in state.nodes)
        if (node.imageModel == null &&
            node.alMacAddress != null &&
            joined.contains(meshNodeMacKey(node.alMacAddress!)))
          node.alMacAddress!,
    ];
    if (missing.isEmpty) return;
    final Map<String, String> models;
    try {
      models = await service.fetchJoinedNodeModels(missing);
    } on ServiceError catch (e) {
      logger.w('$_tag reading the joined nodes\' models failed', error: e);
      return;
    }
    if (!_current(generation) || models.isEmpty) return;
    String? first;
    final nodes = <AddNodesNodeUIModel>[];
    for (final node in state.nodes) {
      final alMac = node.alMacAddress;
      final model = alMac == null ? null : models[meshNodeMacKey(alMac)];
      if (node.imageModel == null && model != null) {
        first ??= model;
        nodes.add(node.withJoinedModel(model));
      } else {
        nodes.add(node);
      }
    }
    _publish(
      generation,
      state.copyWith(nodes: nodes, sceneModel: state.sceneModel ?? first),
    );
  }

  // ---------------------------------------------------------------------------
  // Stop
  // ---------------------------------------------------------------------------

  /// `Stop()` under the lock, logged rather than thrown: the user left the
  /// page, and a failed stop leaves the session to end on its own.
  ///
  /// Uses what [run] captured, never `ref`: it runs after the page has gone.
  ///
  /// The tab notes the stop once the lock is the run's, as the `Stop()` goes
  /// out, not once it is answered: a page opened while the router answers is
  /// then already the stopping screen (#2072). Not before the lock: a `Stop()`
  /// still queued behind another write is lost to a reload, and a note of it
  /// would hold the page reloaded on the stopping screen for a session still
  /// running. A stop that fails takes the note back, so the page opened again
  /// follows the session and offers Cancel, rather than wait for an end that
  /// may not come.
  Future<void> _stop(_StartRun run) async {
    run.owns = false;
    final known = run.session;
    var stopped = true;
    try {
      await run.lock.withLock(() async {
        if (known != null) run.memory.markStopped(known);
        await run.service.stop();
      });
    } on ServiceError catch (e) {
      // The lock's timeout included: it is a `TimeoutError` (#1831).
      logger.w('$_tag Stop() failed', error: e);
      stopped = false;
      if (known != null) run.memory.markStopped(known, stopped: false);
    }
    // Not read yet when the page left before the run's first read landed, or
    // as soon as Start() answered with nobody following it. Read after the
    // stop rather than before, so the stop is not held up by a read: a
    // `Stop()` leaves the counter, so this read is still that session's.
    if (known == null) await _rememberStarted(run, stopped: stopped);
  }

  /// Reads the counter of the session [run]'s `Start()` started, for a run that
  /// stopped it before reading it, so that the page opened again still knows
  /// the session for its own (#2072), [stopped] or not. The firmware stamps the
  /// counter before it answers `Started`, and a `Stop()` leaves it, so this
  /// read is that session's.
  Future<void> _rememberStarted(_StartRun run, {required bool stopped}) async {
    try {
      run.remember((await run.service.fetchSession()).session,
          stopped: stopped);
    } on ServiceError catch (e) {
      // Not known, so a page opened before the session ends calls it busy.
      logger.w('$_tag reading the session we stopped failed', error: e);
    }
  }

  /// The page went away with this flow's session running.
  void _stopOnLeave(_StartRun run) {
    logger.i('$_tag the page closed with a session running; stopping it');
    unawaited(_stop(run));
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  bool _current(int generation) => !_disposed && generation == _generation;

  /// Publishes [next] if [generation] is still the run in charge.
  void _publish(int generation, AddNodesState next) {
    if (!_current(generation)) return;
    if (state.phase != next.phase) {
      logger.i('$_tag phase: ${state.phase.name} → ${next.phase.name}');
    }
    state = next;
  }
}

/// One `Start()` and what it leaves this flow responsible for.
///
/// Per call, not on the notifier: each `Start()`'s answer has to find whether
/// the page was left before it came.
///
/// Holds the service and lock as well, captured when the call is made, because a
/// `Stop()` is sent after the page is gone — on leave, or for a `Start()` that
/// answered after it — and reading a provider through `ref` once the container
/// is disposed throws.
class _StartRun {
  _StartRun(this.service, this.lock, this.memory, this.tabs,
      {required this.isScan, this.targets});

  final AddNodesService service;
  final UspMutationLock lock;

  /// Where this tab remembers its sessions (#2072). Held here, like [service],
  /// because the stop on leaving runs after the page's flow is disposed.
  final AddNodesOwnSessionsNotifier memory;

  /// How this run tells the app's other tabs it follows its session (#2072).
  final AddNodesOwnSessionsService tabs;

  /// Whether this run is a `Scan()` (#2012).
  final bool isScan;

  /// The BLE MACs a `Start(MACAddresses)` named, or null for a `Start()` or a
  /// `Scan()` (#2012).
  final Set<String>? targets;

  /// Whether the router's running session is this run's: set when `Start()`
  /// answers `Started`, cleared once the session ends, another session replaces
  /// it, or this flow stops it.
  ///
  /// What gates every `Stop()`, rather than [AddNodesState.isRunning]. That
  /// counts [AddNodesPhase.starting] too, before `Start()` has answered — and if
  /// it answers `Busy`, the running session is someone else's, the pairing
  /// button's or another client's, which this flow must not stop.
  bool get owns => _owns;
  set owns(bool value) {
    _owns = value;
    _syncAnswering();
  }

  bool _owns = false;

  /// The user left before `Start()` answered. Read twice: in the
  /// lock, where a `Start()` not yet sent is not sent, and on the answer, where a
  /// `Started` is stopped at once. Any other answer started nothing.
  bool stopWhenStarted = false;

  /// The router's counter for this run's session, once read.
  int? get session => _session;
  set session(int? value) {
    _session = value;
    _syncAnswering();
  }

  int? _session;

  /// Stops this tab answering for the session, while it answers.
  void Function()? _stopAnswering;

  /// Answers the app's other tabs for this run's session while it is this
  /// run's and its counter is known (#2072): from the first read, or from the
  /// moment the run follows it again, until it ends, another session replaces
  /// it, or this run stops it.
  void _syncAnswering() {
    final counter = _session;
    if (_owns && counter != null) {
      _stopAnswering ??= tabs.answerWhileFollowing(counter);
    } else {
      _stopAnswering?.call();
      _stopAnswering = null;
    }
  }

  /// The model of each node this run has learnt, by upper-case BLE MAC, in
  /// the order it learnt them (#2120). Not kept across a reload: a session
  /// followed again reads the router's table afresh.
  final models = <String, String>{};

  /// The first model this run learnt, of whichever node: what the motion
  /// draws its node as (`AddNodesState.sceneModel`).
  String? get sceneModel => models.isEmpty ? null : models.values.first;

  /// Notes [counter] as this run's session, here and in [memory] — as
  /// [stopped] already when it is read only once the run has stopped it.
  void remember(int counter, {bool stopped = false}) {
    session = counter;
    memory.remember(AddNodesOwnSession(
      session: counter,
      isScan: isScan,
      targets: targets,
      stopped: stopped,
      recordedAt: clock.now(),
    ));
  }
}
