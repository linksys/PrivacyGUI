// #1496 phase 6, acceptance 6 — the half Dart cannot enforce.
//
// The acceptance asks that "adding a destructive operation without a
// `DisruptionClass` does not compile". Half of that is real and is already the
// compiler's job: `ProximityStrategy.canRecoverFrom` switches over
// `DisruptionClass` with no `default:`, so a new *class* cannot be added without
// every mode stating an opinion about it.
//
// The other half is not expressible. Nothing in the type system knows what an
// "operation" is; an author who adds a new `Future<void> wipeVpnConfig()` and
// simply does not call `OperationGuard.enforce` breaks no signature and gets no
// error. The usual escape — make the destructive call require a token only the
// guard can mint — does not close it either: the new method just would not ask
// for the token. So the property is bought here instead, with two censuses, and
// the shortfall is stated in the PR rather than papered over.
//
//   1. **The seam roster.** Five methods, each pinned to the class it declares,
//      asserted by *adjacency* — the guard must be the first statement of the
//      method. Presence anywhere in the file is not enough: a guard below the
//      `await` it is meant to prevent passes a substring check and leaves a
//      resetting router. This is the lesson `session_teardown_call_sites_test.dart`
//      records from phase 5, where `contains(gate)` was measured to be vacuous.
//
//   2. **The command inventory.** Every call in `lib/` to *any* of the
//      codegen classes in `_operationClasses`, pinned per file **with
//      repeats**. This is the census that can see a *new* operation, because a
//      new one has to reach the router through one of these calls. It found
//      something the ticket's own five-row table had missed on its first run —
//      see `_unguardedByDesign`.
//
//      It covered two of the five until review of PR #1513 asked why acceptance
//      6's compile-time clause was unmet. The clause is unmeetable, but the
//      answer exposed something that was not: the census stood in for it over
//      40% of the operate surface, so a destructive command was caught only if
//      it happened to live in the right class. The three former exclusions are
//      now waivers pinned per call site — see `_notDestructive`.
//
// FALSIFIED IN TWELVE DIRECTIONS. All eleven tests passed on their first run, which
// is the state a source-scanning census is least trustworthy in — a regex that
// matches nothing looks exactly like a codebase that is correct. So each
// assertion was made to fail on purpose, and each failed where it should:
//
//   move `factoryReset`'s guard below its `try {`  → factoryReset's seam test
//   give `_runUpload` the wrong class              → _runUpload's seam test
//   delete `reboot`'s guard outright               → the count test
//   short-circuit a class inside OperationGuard    → "holds no part of the policy"
//   add an unrostered destructive call site        → inventory + reachability
//   ...and then roster it, still with no caller    → reachability alone
//
// and four more after review found the first six were bought with censuses that
// were each weaker than they read:
//
//   make the import/export strip greedy           → the corpus test, FIRST of 9
//   drop one duplicate `download` from the roster  → inventory alone
//   give the waived `pnp_service` a 2nd command    → inventory + reachability
//   delete the relogin after a password change     → the password test alone
//
// The last pair is why the reachability test exists at all: the inventory map
// notices a *new* call site, but it stops noticing the moment someone appeases it
// by adding a line, and a rostered command with nothing guarding it is the
// original bug wearing the census's own paperwork.
//
// The greedy-strip mutant is worth a second look, because it is the one that
// shows what the corpus test is for. Emptying the corpus fails nine of eleven
// tests — but the two survivors are "the guard holds no part of the policy" and
// reachability, i.e. the two assertions phrased negatively, which an empty file
// satisfies perfectly. A negative assertion over a scanned corpus is only as good
// as the proof that the corpus is real, and that is a separate test on purpose.
//
// And two more from PR #1513's review, both aimed at this census rather than at
// the code it watches:
//
//   rename `enforce` to `requireAllowed` everywhere → 5 seam tests + the count
//   a speed test calling `downloadDiagnostic`       → inventory + reachability
//
// The rename mutant is here because the review reply that first went out claimed
// this census could not survive one. It can: the count test asserts *exactly*
// five `.enforce(DisruptionClass.` sites, so a rename reads as zero and takes the
// five adjacency tests down with it. Six red tests, and the claim was wrong.
//
// The speed-test mutant is the one that changed the code. Added to `pingTest()`,
// which already holds a waived `NetworkDiagnostics.ping`, it fires the inventory
// (the file's pinned list is short one command) and reachability (the new command
// is unwaived, so the file it lives in loses the waiver its neighbours earned —
// which is what keying waivers on `(file, command)` buys). Against the two-class
// census it was **green in all eleven**, and that measurement is why
// `_operationClasses` now names five.
//
// And two more from round 2 of that review, which pointed out that the waivers the
// widening created are strings and nothing checked they still hit anything. Now
// thirteen tests, and both mutants land:
//
//   rename the command in a `_notDestructive` entry  → _notDestructive + reachability
//   rename the command in `_unguardedByDesign`       → _unguardedByDesign + reachability
//
// Reachability going red alongside each is the honest reading of what a stale
// waiver costs: the site stops being accounted for. It is not a substitute, because
// reachability is a *negative* assertion over two hops of class names — a waived
// file whose neighbour happens to hold a seam for something else passes it — which
// is the same lesson the greedy-strip mutant above teaches about negative
// assertions.
//
// WHY NOT A WIDGET TEST. The affordances are hidden by phase 7 (#1497) through
// `SurfaceStrategy`, so a widget test would assert about the layer that is about
// to change, and would go green for the wrong reason the moment a button moves.
// The enforcement floor is at the notifier, and it has behavioural tests there
// (`usp_admin_notifier_test.dart`, `firmware_update_notifier_test.dart`); what
// those cannot see is the seam that nobody wrote.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The guarded seams: which method declares which [DisruptionClass].
///
/// Pinned rather than discovered, because adding a destructive operation has to
/// be a decision. This list is the mechanism by which a new one gets asked what
/// it costs — a discovered set would answer the question by not asking it.
///
/// Four of the six are allowed in every mode, and they are the more important
/// half. With only the two refusals wired, `reboot` and `factoryReset` would
/// differ by the *presence* of a check and a reader could not tell whether reboot
/// is permitted or whether somebody forgot — which is the exact confusion that
/// put the two operations in the same mental bucket to begin with.
const _seams = <({String file, String method, String disruption})>[
  (
    file: 'lib/page/admin/providers/usp_admin_notifier.dart',
    method: 'reboot',
    disruption: 'transientRestart',
  ),
  (
    file: 'lib/page/admin/providers/usp_admin_notifier.dart',
    method: 'factoryReset',
    disruption: 'credentialLoss',
  ),
  (
    file: 'lib/page/firmware_update/providers/firmware_update_notifier.dart',
    method: '_runUpload',
    disruption: 'transportLoss',
  ),
  // Allowed in RA, and it reads like a contradiction: the local *flow* is refused
  // there, but not by this step. Installing an image the router already holds
  // only restarts the box; *pushing the bytes* is what needs the router's own host,
  // so `_runUpload` is where the refusal belongs. Since #1997 this step is private
  // and only `runManualInstall` reaches it, after `_runUpload` — so in RA no test
  // can reach it behaviourally, and this row is where its class is pinned.
  (
    file: 'lib/page/firmware_update/providers/firmware_update_notifier.dart',
    method: '_triggerInstall',
    disruption: 'transientRestart',
  ),
  // #1551. The router-side OTA install: `Download` on the virtual `ota` instance,
  // `AutoActivate="true"`, and no URL. Same class as the cloud-URL
  // `triggerOtaInstall` it replaced, for the same reason — the router fetches over
  // its own uplink, so nothing on the agent's path is destroyed and it is allowed in
  // remote assistance.
  //
  // **The pair is now a single row.** `triggerOtaInstall` had a row here while it sat
  // in the tree with no caller, because a guard on a parked method costs nothing and
  // its absence would have been indistinguishable from an oversight. It was deleted on
  // 2026-09-16 (#1550's "separate decision", decided), so there is one OTA install to
  // guard — and it is still an install that pulls an image from the OTA server, just
  // one the router fetches for itself. The seam is here because of what it does to the
  // router, which never depended on who called the cloud.
  (
    file: 'lib/page/firmware_update/providers/firmware_update_notifier.dart',
    method: '_triggerRouterOtaInstall',
    disruption: 'transientRestart',
  ),
  // #876. One seam for both node commands, because they are one class: a mesh
  // agent's reboot and its factory reset leave the controller's admin
  // credential and the RA path alone, so the session survives either. That
  // differs from the controller's own factory reset (`credentialLoss`, above)
  // on purpose (decided 2026-10-20), and from 1.0's `ErrorDisallowedRemoteCall`.
  // If the agent that gives the session its path is one of the targets, the
  // browser loses the router as it would on a link drop, which is
  // transientRestart's own description.
  (
    file: 'lib/page/topology/providers/node_action_notifier.dart',
    method: 'run',
    disruption: 'transientRestart',
  ),
];

/// The guard's own file, which must contain no per-class branching.
const _guard = 'lib/core/mode/operation_guard.dart';

/// The codegen classes in `lib/generated/` that can issue a TR-181 **Operate**
/// and are censused here.
///
/// **Not all of them.** `MacFilterNetworkOperations` and `TimeSettingsOperations`
/// came in with the dev-2.7.2 merge (#1658) after this list was last widened and
/// are not on it, so their call sites are invisible below. Adding one is the same
/// edit `BleOnboardingOperations` got (#879): the class here, its live call sites
/// in [_commandCallSites], and each either a seam or a waiver with its reason.
///
/// Wider than the two classes that hold today's destructive commands, on purpose.
/// Review of the epic asked why acceptance 6's compile-time clause was unmet; it
/// cannot be met (see the header), but the census standing in for it was
/// answering a narrower question than the acceptance asked — it saw a new
/// destructive command only if that command happened to live in
/// `DeviceOperations` or `FirmwareOperations`.
/// A speed test calling `NetworkDiagnostics.downloadDiagnostic` saturates the
/// very WAN uplink an RA session rides and would have been invisible here.
///
/// Widening the list moves the three former exclusions from **prose to
/// waivers**: their live call sites are pinned in [_commandCallSites] and each is
/// named in [_notDestructive] with the reason it needs no seam. The difference is
/// what happens on the next edit — the prose version described a codebase and a
/// reader had to notice it had changed, this version fails.
///
/// It is deliberately the *operate* surface and not "everything destructive". A
/// TR-181 **Set** can be as destructive as an Operate —
/// [_reauthAfterPasswordChange] is exactly that case — and no census here can see
/// it, because a Set is how every ordinary settings write goes out too. That
/// residual is stated on #1496 rather than papered over with a pattern that would
/// match the whole app.
const _operationClasses = <String>[
  'BleOnboardingOperations',
  'ConnectedDevicesOperations',
  'DataElementsNetworkOperations',
  'DeviceOperations',
  'FirmwareOperations',
  'NetworkDiagnostics',
  'SetupOperations',
  'WanOperations',
];

/// Every call site of [_operationClasses] in `lib/`, pinned per file.
///
/// Sorted, and **repeats kept**. The first draft de-duplicated per file with a
/// `.toSet()`, which is a hole big enough to drive the original bug through: a
/// second method in an already-listed file calling an already-listed command
/// changed nothing in the census, so `usp_firmware_update_service.dart` could
/// grow a third unguarded `FirmwareOperations.download` and stay green. Counting
/// makes that a red diff. The cost is that splitting or merging a call needs an
/// edit here, which is the intended price.
///
/// It then grew exactly that third `download` (#1550), which is the census
/// working: the count went from two to three, this file went red, and the new
/// call had to state what it costs before it could be green again. Then a fourth
/// (#1551), the same way — and then back to three, when the cloud-URL
/// `triggerOtaDownload` was deleted on 2026-09-16 and this file went red in the
/// other direction. **The count moving down is the census working too**: a deleted
/// flash has to be accounted for, or the number stops meaning anything. Two of the
/// three are flashes with a seam each; the remaining one is a look with none, and
/// the difference is argued at the call site below rather than waived.
const _commandCallSites = <String, List<String>>{
  // Start() twice: without a list (PnP) and with MACAddresses (the topology,
  // #2012). Both waived in _notDestructive, as is the topology's Scan().
  'lib/page/add_nodes/services/add_nodes_service.dart': [
    'BleOnboardingOperations.scan',
    'BleOnboardingOperations.start',
    'BleOnboardingOperations.start',
    'BleOnboardingOperations.stop',
  ],
  // #1778: a scan of one controller radio's channels, waived in _notDestructive.
  'lib/page/channel_finder/services/channel_finder_service.dart': [
    'DataElementsNetworkOperations.channelScanRequest',
  ],
  'lib/page/admin/services/usp_admin_service.dart': [
    // The whole-network pair and the router-only pair are one operation each,
    // behind the same two seams: which pair goes out is read from the router
    // right before the call (#1777).
    'DataElementsNetworkOperations.factoryResetAll',
    'DataElementsNetworkOperations.rebootAll',
    'DeviceOperations.factoryReset',
    'DeviceOperations.reboot',
  ],
  'lib/page/topology/services/usp_node_action_service.dart': [
    'DataElementsNetworkOperations.factoryResetNode',
    'DataElementsNetworkOperations.rebootNode',
  ],
  // #2117: the record of an offline node, waived in _notDestructive.
  'lib/page/topology/services/usp_node_removal_service.dart': [
    'ConnectedDevicesOperations.removeHost',
  ],
  'lib/page/firmware_update/services/firmware_local_upload_service.dart': [
    'FirmwareOperations.chunkedPush',
  ],
  'lib/page/firmware_update/services/usp_firmware_update_service.dart': [
    // Three calls to one command, and only two of them install anything:
    // triggerLocalDownload (file:// URL), requestOtaCheck (#1550) and
    // requestOtaInstall (#1551). A fourth, triggerOtaDownload (cloud URL), was
    // deleted with the cloud path on 2026-09-16. The last two are the pair worth
    // reading together — the same `Download` on the same virtual `ota` instance with
    // **no URL at all**, separated by one argument.
    // `AutoActivate` is what picks the mode: `"true"` is `fwupd -m 2`, whose own
    // usage string reads `checking / downloading / flashing / rebooting`, and
    // `"false"` is `-m 3`, `check for forced update`. Each sends that one argument
    // and nothing else — asserted both ways in
    // `usp_firmware_update_service_test.dart` — so the difference between looking
    // and flashing is a value, not a keystroke, and it is the value each method's
    // name promises.
    //
    // What was measured, on the bench run that found nothing: `fwup_state` went
    // 0→1→0 and never reached 3 (3 is downloading/flashing), `fwup_progress`
    // stayed at 0 throughout, and sysmngr logged `FirmwareImage OTA: check only
    // (fwupd -m 3)`. What was *not* measured: the bench could never be made to
    // find a new image, so mode 3's behaviour after it finds one is inferred —
    // from `-m 4` existing separately as `check for forced update and install`,
    // which is the firmware's own vocabulary rather than an observation of ours.
    // If that inference is ever wrong this call downloads and flashes, and then
    // it needs the seam its two neighbours have; it is written down here so the
    // question has somewhere to be asked.
    //
    // The session the *check* runs over is the one it answers on, so on today's
    // reading it has no seam above it and no DisruptionClass to choose. The other
    // two keep theirs (`_triggerInstall` / `_triggerRouterOtaInstall` in _seams).
    //
    // Deliberately NOT an entry in _notDestructive. That set is keyed on
    // `(file, command)`, and all three calls here are `FirmwareOperations.download`
    // — so a waiver naming the check would name the two flashes as well and hand
    // a reset-the-router-remotely command the exemption a version check earned.
    // Left unwaived, it stays in the reachability test, which the file passes on
    // the seams its neighbours own. That is a weaker claim than a waiver would be
    // and it is the honest one: this census cannot tell the three apart, and the
    // argument for the check is the value of `AutoActivate`, which lives in the
    // code.
    'FirmwareOperations.download',
    'FirmwareOperations.download',
    'FirmwareOperations.download',
  ],
  'lib/page/instant_setup/services/pnp_status_service.dart': [
    'SetupOperations.setUserAcknowledgedAutoConfig',
  ],
  'lib/page/internet_settings/services/usp_internet_settings_service.dart': [
    'WanOperations.renewDhcpLease',
    'WanOperations.renewDhcpv6Lease',
  ],
};

/// Call sites in [_commandCallSites] with no seam above them, and why — none
/// since #1816's review.
///
/// Its one member was `PnpService.reboot()`, which wrapped
/// `DeviceOperations.reboot` and **had no caller**. A guard on a method nothing
/// calls can never be wrong and never be right, so it was waived here rather
/// than decorated for the sake of a green census. The review removed the dead
/// method, and the waiver with it.
///
/// The set stays as the place for the next such site. A command with no caller
/// is named here instead of quietly omitted, because the day it acquires a
/// caller is the day it needs a seam.
///
/// Keyed on `(file, command)` and not on the file. A per-file exemption is an
/// exemption for everything that file ever comes to do, and a file-shaped
/// waiver would cover an added command silently. This shape makes an added
/// command in an exempt file fall out of the exemption and into the
/// reachability test.
const _unguardedByDesign = <({String file, String command})>{};

/// Operate call sites that are live and need no seam, because the command itself
/// costs the session nothing. Measured 2026-09-09.
///
/// A separate set from [_unguardedByDesign] rather than more entries in it,
/// because the two waivers expire on opposite events. Those are waived for having
/// **no caller** and need a seam the day they acquire one; these are waived for
/// **what they do** and would need one only if that changed. Collapsing them
/// would leave a reader unable to tell which question a waiver had answered.
///
/// * `NetworkDiagnostics` has no call site left: its one, `ping` from
///   `PnpService.pingTest()` — an ICMP echo to `8.8.8.8`, waived here — went with
///   that dead method in #1816's review. The class stays censused, because the
///   members that *would* matter — `downloadDiagnostic`, `uploadDiagnostic`,
///   `udpEchoDiagnostic`, `serverSelectionDiagnostic` — are declared by codegen
///   and would reach the router through it.
/// * `WanOperations.renewDhcpLease` / `.renewDhcpv6Lease` — the likeliest waiver
///   here to go wrong, because a renew *does* drop the WAN address and the WAN is
///   the RA path. Waived because it costs at most `transientRestart`: the router
///   re-acquires the address itself, and Guardian's tunnel is dialled outward by
///   the agent, so nothing on the browser's side needs to learn the new one. Both
///   proximity strategies answer `transientRestart` alike, so a seam would refuse
///   nothing in any mode that exists. A member that ever *holds* the WAN down — a
///   release with no renew — is `transportLoss` and belongs in `_seams`.
/// * `SetupOperations.setUserAcknowledgedAutoConfig` — records an
///   acknowledgement. (`setConfigured` is uncalled and deliberately out of PnP's
///   TR-181 scope.)
/// * `BleOnboardingOperations.start` / `.stop` (#879) — a session over the
///   controller's own Bluetooth that hands the mesh backhaul credential to an
///   unconfigured node. Nothing on the session's path is touched: measured
///   2026-10-23 on two M60s on FW 2.0.3.26102124, a whole run from `Start()` to
///   the node listed in DataElements with a Wi-Fi backhaul, the page polling over
///   a wired client of the controller — every USP request 200, no 401, and one
///   SSE stream open from before `Start()` until the app was closed. Not measured:
///   whether the controller's own Wi-Fi clients blink while the new node joins
///   the backhaul — and that is not a cost this guard could weigh, because both
///   proximity strategies answer `transientRestart` alike. Remote assistance does
///   not reach these calls in any case: `SurfaceStrategy.addNodesEntry` offers the
///   flow on the local surface only.
/// * `BleOnboardingOperations.scan`, and `.start` with `MACAddresses` (#2012) —
///   the topology's Add nodes scans first and onboards only the nodes the user
///   checks. `Scan()` is the BLE scan alone: the controller logs "discovery
///   only, nothing will be onboarded" and the session ends `Scanned` with every
///   row `Pending`. A listed `Start()` is the session above, limited to the
///   listed nodes. Measured 2026-12-01 on an M60 on FW 2.0.4.26112904, from a
///   wired client of the controller: two scans and two listed starts, each
///   followed by the page to its end, and both starts to a node listed in
///   DataElements with a Wi-Fi backhaul. The same entry rule keeps both off the
///   remote surface.
/// * `DataElementsNetworkOperations.channelScanRequest` (#1778) — Channel
///   Finder asks one of the controller's radios to scan a list of channels for
///   100 ms each and store what it saw. It changes no setting, and the radio
///   returns to its channel by itself. Measured 2026-11-26 on an M60 on the FW
///   test image 2.0.4.26112521: three scans from a wired client of the
///   controller finished without an error, and the same session went on to the
///   dashboard, the diagnostics and Wi-Fi Settings. The requests were not
///   recorded, so "untouched" is that observation, not a capture. FW measured
///   a wireless backhaul during a neighbour scan, which takes the radios off
///   channel for longer: no lost pings, round-trip time up to about 170 ms
///   (FWDEV#277). Not measured: what a Wi-Fi client of the radio notices.
///   `NeighboringWiFiDiagnostic()` is not censused here: it is not a codegen
///   call, and the page runs it through `SseOperationAwaiter` like the manual
///   diagnostics.
/// * `ConnectedDevicesOperations.removeHost` (#2117, FWDEV#322) — deletes the
///   controller's `Device.Hosts` record of one MAC, and the copies hostmngr
///   keeps on flash. Nothing restarts: hostmngr removes the record and
///   answers synchronously, in a few seconds at most (FWDEV#322, Timing). It
///   refuses a MAC that DataElements lists
///   and an online client, the controller's own ID included, so it cannot
///   take a reachable unit, or the client the session rides on, out of the
///   table. Measured by FW 2026-12-10 on a Pinnacle 2.0v2 controller, FW
///   2.0.5 with hostmngr patch 9002, through obuspa's CLI: `Removed` for a
///   powered-off agent, `NotFound` on a second call, 7002 for an agent in
///   the mesh, an online client and the controller's own ID. Not yet
///   measured from the app's own session.
const _notDestructive = <({String file, String command})>{
  (
    file: 'lib/page/channel_finder/services/channel_finder_service.dart',
    command: 'DataElementsNetworkOperations.channelScanRequest',
  ),
  (
    file: 'lib/page/add_nodes/services/add_nodes_service.dart',
    command: 'BleOnboardingOperations.scan',
  ),
  (
    file: 'lib/page/add_nodes/services/add_nodes_service.dart',
    command: 'BleOnboardingOperations.start',
  ),
  (
    file: 'lib/page/add_nodes/services/add_nodes_service.dart',
    command: 'BleOnboardingOperations.stop',
  ),
  (
    file: 'lib/page/instant_setup/services/pnp_status_service.dart',
    command: 'SetupOperations.setUserAcknowledgedAutoConfig',
  ),
  (
    file: 'lib/page/topology/services/usp_node_removal_service.dart',
    command: 'ConnectedDevicesOperations.removeHost',
  ),
  (
    file:
        'lib/page/internet_settings/services/usp_internet_settings_service.dart',
    command: 'WanOperations.renewDhcpLease',
  ),
  (
    file:
        'lib/page/internet_settings/services/usp_internet_settings_service.dart',
    command: 'WanOperations.renewDhcpv6Lease',
  ),
};

/// Whether [site] has a stated reason to carry no seam.
///
/// The union is taken here, at the one place that asks, so that neither set can
/// quietly become the other's dumping ground.
///
/// A union is the right shape *for this question* — "does anything account for
/// this site" has one answer either way — and review round 2 is right that it is
/// the wrong shape for every other question about a waiver. So the two sets are
/// asserted separately, each against its own expiry condition, in `every waiver
/// still names a live call site`.
///
/// Those two run *beside* this predicate, not before it. `package:test` executes
/// tests in declaration order but does not gate later ones on earlier ones, so a
/// stale waiver reds the expiry test while the reachability test runs anyway — and
/// can pass, on a seam some other command in the same file earned. An earlier
/// version of this comment claimed the precedence, which round 3 caught: there is
/// no such guarantee, and the two verdicts have to be read together. The expiry
/// failure is the one that names which question stopped being answered.
bool _waived(({String file, String command}) site) =>
    _unguardedByDesign.contains(site) || _notDestructive.contains(site);

/// The operation that looks like `credentialLoss` and is not, plus the line that
/// makes it not.
///
/// `UspAdminNotifier.setAdminPassword` changes the admin password the RA session
/// is authenticating with, which is the same *thing* a factory reset destroys —
/// and it is invisible to both censuses above, because it goes out as a TR-181
/// **Set** through `_svc.updatePassword` rather than as an Operate on one of
/// [_operationClasses]. Left unguarded on a measurement, not an oversight: the
/// notifier immediately calls [reauthCall] with the password the operator has
/// just typed, and falls back to `logout()` if that fails. Nothing becomes
/// unknown. A factory reset is refused precisely because its replacement
/// credential is printed on the router's label, where a remote agent cannot read
/// it; here the replacement is on the operator's screen.
///
/// Asserted rather than only explained, because the exclusion is exactly as good
/// as that one call: delete the re-authentication and a password change *does*
/// end an RA session with no way back, at which point it needs a seam and a
/// `credentialLoss`.
const _reauthAfterPasswordChange = (
  file: 'lib/page/admin/providers/usp_admin_notifier.dart',
  method: 'setAdminPassword',
  reauthCall: 'reloginWithNewPassword',
);

void main() {
  /// `lib/` sources with `//` comments and import/export directives stripped,
  /// and all whitespace collapsed.
  ///
  /// Comments go for the reason every census in `test/core/mode/` strips them:
  /// the doc comment above each seam explains its `DisruptionClass` in prose, so
  /// a scan that read comments could be satisfied by the explanation of a guard
  /// that had been deleted. `(?<!:)` keeps `https://` inside a string literal
  /// from starting a comment — the same expression as
  /// `session_teardown_call_sites_test.dart`, deliberately, because two censuses
  /// over one corpus disagreeing about what a comment is would be a way for one
  /// of them to be quietly weaker.
  ///
  /// Directives go for [_reachableFromSeam]'s sake: it decides "file A uses file
  /// B's class" by looking for B's class names in A, and `import '...' show Foo;`
  /// is a mention of `Foo` by a file that may never call it. Removing them costs
  /// the other assertions nothing — an import names a *path* in snake_case, so it
  /// cannot match a `PascalCase.method` call or a seam signature — and it is done
  /// after the collapse so one pattern covers the multi-line `show` form too.
  ///
  /// Whitespace is collapsed so the adjacency patterns below survive
  /// `dart format`, which wraps the same call two different ways depending on how
  /// long the operation label is. Matching layout instead of structure would make
  /// this file fail on a reformat and pass on a deleted guard.
  late final Map<String, String> sources = {
    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => !f.path.startsWith('lib/l10n/')))
      f.path: f
          .readAsStringSync()
          .split('\n')
          .map((l) => l.replaceFirst(RegExp(r'(?<!:)//.*$'), ''))
          .join('\n')
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceAll(RegExp(r"\b(?:import|export)\s+'[^']*'[^;]*;"), ''),
  };

  test('the stripped corpus is still recognisable code', () {
    // Guards the guard. An over-eager strip would empty the corpus, and an empty
    // corpus makes the inventory census pass (nothing matches, so nothing is a
    // call site) while the seam assertions fail with a message about the seams
    // rather than about the stripper. Fail here, where the cause is named.
    expect(sources[_guard], contains('class OperationGuard'));
    for (final seam in _seams) {
      expect(sources[seam.file], contains('${seam.method}('),
          reason: '${seam.file} stripped down to something without '
              '${seam.method} in it');
    }
    // And the directive strip took only directives. `usp_admin_service.dart`
    // imports the codegen class it calls, so if the pattern had eaten past the
    // `;` the inventory would find nothing here and call that a clean census.
    expect(
      sources['lib/page/admin/services/usp_admin_service.dart'],
      allOf(
        isNot(contains('import ')),
        contains('DeviceOperations.factoryReset'),
      ),
      reason: 'the import/export strip either missed a directive or ran past '
          'one into the code after it',
    );
  });

  group('every destructive seam declares its class, first thing (acceptance 6)',
      () {
    for (final seam in _seams) {
      test('${seam.method} is ${seam.disruption}', () {
        // Signature → `{` → the guard call, with nothing in between. The zero
        // tolerance is the whole point: `_setState`, an `await`, or a read of
        // `_pickedBytes` before the guard means the operation has begun to
        // happen before anyone asked whether it may.
        final pattern = RegExp(
          '\\b${seam.method}'
          r'\(\s*\{?[^)]*\}?\s*\)\s*async\s*\{\s*'
          r'ref\s*\.\s*read\(\s*operationGuardProvider\s*\)\s*'
          r'\.\s*enforce\(\s*DisruptionClass\.'
          '${seam.disruption}\\b',
        );

        expect(
          sources[seam.file],
          matches(pattern),
          reason: '${seam.file}: ${seam.method} must open with '
              'ref.read(operationGuardProvider).enforce('
              'DisruptionClass.${seam.disruption}, operation: ...). Either it is '
              'missing, it names a different class, or something runs before it. '
              'The last case is the dangerous one and is why this is an '
              'adjacency match and not a contains(): a guard that throws after '
              'the USP command has gone out leaves a router that is already '
              'resetting, an error dialog, and — remotely — nobody in the '
              'building who can read the label the password just reverted to.',
        );
      });
    }

    test('and there are exactly ${_seams.length} of them', () {
      final enforceCall = RegExp(r'\.enforce\(\s*DisruptionClass\.');
      final perFile = <String, int>{};
      var total = 0;
      sources.forEach((path, src) {
        final n = enforceCall.allMatches(src).length;
        if (n == 0) return;
        perFile[path] = n;
        total += n;
      });

      expect(
        total,
        _seams.length,
        reason: 'found $total enforce() call sites in '
            '${Map.fromEntries(perFile.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))}, '
            'expected ${_seams.length}. More means a destructive operation was '
            'guarded without being added to _seams, so nothing pins the class it '
            'chose; fewer means one of them lost its guard. Either way the '
            'roster and the code disagree, and the roster is the thing reviewers '
            'read.',
      );
    });
  });

  test('a password change re-authenticates, which is why it needs no seam', () {
    const r = _reauthAfterPasswordChange;
    // Same method, not merely the same file: the point is that the operator's
    // new password is used before control returns to the caller. 380 collapsed
    // characters apart today; the bound is loose enough to survive an added log
    // line and tight enough that the call cannot drift into a neighbour.
    expect(
      sources[r.file],
      matches(RegExp('\\b${r.method}\\(.{0,900}?\\b${r.reauthCall}\\b',
          dotAll: true)),
      reason: '${r.file}: ${r.method} no longer re-authenticates via '
          '${r.reauthCall} within its own body. That call is the entire reason '
          'this operation is absent from _seams — with it, the replacement '
          'credential is the one the operator just typed; without it, changing '
          'the password is credentialLoss with all of a factory reset\'s '
          'consequences and none of its warning, and it needs a seam declaring '
          'DisruptionClass.credentialLoss.',
    );
  });

  test('the guard holds no part of the policy', () {
    // `OperationGuard.allows` delegates to `ProximityStrategy.canRecoverFrom`,
    // and the moment it mentions a specific class it has started to hold an
    // opinion — at which point "which operations are refused" has two homes and
    // the copy nobody edits is the one a new class gets wrong. Note this is a
    // stronger claim than operation_guard_test.dart's delegation assertion, which
    // a hard-coded table matching today's policy would satisfy.
    expect(
      sources[_guard],
      isNot(contains('DisruptionClass.')),
      reason: '$_guard names a specific DisruptionClass in code. The guard is '
          'allowed to *take* one and pass it on; branching on one makes it the '
          'second place cause 4 lives. If a class genuinely needs different '
          'handling at the seam — a different error, a confirmation — that '
          'belongs to the caller, which knows what operation it is performing.',
    );
  });

  group('the destructive command inventory', () {
    /// Path → sorted `Class.method` calls found in it, repeats included.
    late final Map<String, List<String>> found = () {
      final pattern = RegExp('(${_operationClasses.join('|')})'
          r'\.([a-zA-Z_]\w*)');
      final result = <String, List<String>>{};
      sources.forEach((path, src) {
        // The declarations themselves are not call sites.
        if (path.startsWith('lib/generated/')) return;
        final calls = pattern.allMatches(src).map((m) => m[0]!).toList()
          ..sort();
        if (calls.isNotEmpty) result[path] = calls;
      });
      return result;
    }();

    test('nothing new reaches a destructive TR-181 command', () {
      expect(
        found,
        _commandCallSites,
        reason: 'the set of call sites into '
            '${_operationClasses.join(' / ')} changed. This is the census that '
            'can see a destructive operation nobody classified: a new one has to '
            'get to the router through one of these calls, and it will not have '
            'a DisruptionClass unless somebody chose one. Add the call site here '
            'and give the operation a seam in _seams — or, if it genuinely has '
            'no caller and therefore no seam, add it to _unguardedByDesign with '
            'the reason, as PnpService.reboot was until #1816 removed it.',
      );
    });

    /// Every `(file, command)` pair the scan actually found.
    late final Set<({String file, String command})> foundSites = {
      for (final e in found.entries)
        for (final command in e.value) (file: e.key, command: command),
    };

    group('every waiver still names a live call site', () {
      // Both waiver sets are keyed on `(file, command)` strings, so a rename on
      // either half turns a waiver into a non-match — and a non-match is silent in
      // the direction that matters. The census above only compares `found` against
      // `_commandCallSites`, so renaming a command in the code *and* in
      // `_commandCallSites` while forgetting the waiver keeps that test green and
      // drops the site into the reachability test below, which will pass it if
      // anything above it happens to hold a seam for some other command. The site
      // is then unguarded and nothing says so.
      //
      // Two tests rather than one over the union, because the two sets go stale for
      // opposite reasons and the message has to say which question stopped being
      // answered.

      test('_unguardedByDesign', () {
        final stale = _unguardedByDesign.difference(foundSites).toList();
        expect(
          stale,
          isEmpty,
          reason: 'these entries waive a call site that no longer exists: '
              '$stale. This set means "destructive, but the wrapper has no '
              'caller", so a vanished site is one of two things. If the call was '
              'deleted, delete the entry. If it was renamed or moved, the waiver '
              'has silently stopped applying to a call that is still there — and '
              'the reason it was waived was never that it is safe, only that '
              'nothing reached it. Check whether it has a caller now, because '
              'that is the event this entry was written to expire on.',
        );
      });

      test('_notDestructive', () {
        final stale = _notDestructive.difference(foundSites).toList();
        expect(
          stale,
          isEmpty,
          reason: 'these entries waive a call site that no longer exists: '
              '$stale. This set means "live, but the command costs the session '
              'nothing", and the measurement was against a specific command — '
              '`ping` is an ICMP echo, `renewDhcpLease` re-acquires an address '
              'the agent dials out from. A renamed command is not the command '
              'that was measured. Re-read the reason on the entry against what '
              'the code now calls before moving the string.',
        );
      });
    });

    test('every command call site is reachable from a guarded seam', () {
      // Files holding a guard, plus the files that only *wrap* a command and are
      // called by one. Deliberately a reachability claim rather than a
      // per-file-has-a-guard claim: the guards live at the notifier and the
      // commands live two layers down in the services, so requiring a guard in
      // the same file would push five `enforce` calls into the service layer and
      // duplicate them — the services are shared, and a service is not where a
      // mode policy belongs.
      final guardedSeamFiles = _seams.map((s) => s.file).toSet();
      // A file is waived only if *every* command in it is waived by name, so a
      // new command in an exempt file lands back in this test rather than
      // inheriting the waiver its neighbour earned.
      final unaccounted = found.entries
          .where((e) => !e.value
              .every((command) => _waived((file: e.key, command: command))))
          .map((e) => e.key)
          .where((path) => !_reachableFromSeam(path, sources, guardedSeamFiles))
          .toList()
        ..sort();

      expect(
        unaccounted,
        isEmpty,
        reason:
            'these files issue a destructive command and nothing above them '
            'asks the mode first: $unaccounted. Give the operation a seam in a '
            'notifier that calls OperationGuard.enforce, or record it in '
            '_unguardedByDesign with the reason it needs none.',
      );
    });
  });
}

/// Whether any class declared in [path] is named by a seam file, or by a file
/// that is itself named by one.
///
/// Two hops, by class name, and [hops] is a hard bound rather than a tuning
/// knob: without it, two files that mention each other's classes — which is
/// ordinary between a service and its strategy — recurse until the stack ends,
/// and the failure would read as a crash in a mode test rather than as what it
/// is. Two was sized for the firmware upload, whose notifier named
/// `FirmwareLocalUploadService`, which named the `FirmwareHttpUploadStrategy`
/// that pushed the chunks. #1874 folded that strategy into the service, so the
/// chain is one hop now; the bound stays as headroom rather than as a measure.
///
/// Name-matching is not call-graph analysis; a full walk would need a resolved
/// AST for a claim this test does not make. The primary net is the exact map
/// above, which fails on *any* new call site. This one adds the case that map
/// cannot see: a new call site that was dutifully added to `_commandCallSites`
/// and then never given a guarded caller.
///
/// The mention must be a whole word. A bare `contains` let `FirmwareUpdateState`
/// satisfy a search for `FirmwareUpdate`, which is not a hypothetical in a
/// codebase whose classes are `Foo`, `FooState`, `FooNotifier` and `FooService` —
/// every one of them would have vouched for every other. Import directives are
/// already gone from the corpus for the same reason: they are mentions that are
/// not uses.
bool _reachableFromSeam(
  String path,
  Map<String, String> sources,
  Set<String> seamFiles, {
  int hops = 1,
}) {
  // Every class in the file, not just the first: a file whose first declaration
  // is an exception type would otherwise be judged by a name nobody imports.
  final classNames = RegExp(r'class\s+(\w+)')
      .allMatches(sources[path] ?? '')
      .map((m) => m[1]!)
      .toSet();
  if (classNames.isEmpty) return false;

  final asWords = classNames.map((n) => RegExp('\\b$n\\b')).toList();
  bool namedIn(String src) => asWords.any((r) => r.hasMatch(src));

  if (seamFiles.any((seamFile) => namedIn(sources[seamFile]!))) return true;
  if (hops <= 0) return false;
  return sources.entries.any((e) =>
      e.key != path &&
      namedIn(e.value) &&
      _reachableFromSeam(e.key, sources, seamFiles, hops: hops - 1));
}
