// Composed scenes, not builders — see `test/mocks/test_data/` one directory up,
// and `port_forwarding_scene_data.dart`'s header for the full statement of the
// split. Top-level finals holding whole `PnpState`s, ready to hand to
// `pnpOverrides()`.
//
// ## Why the PnP flow needs composed states at all (#1378)
//
// Every other page in the layout gate is a *destination*: it fetches, and its
// provider's state is "loading" then "loaded". The PnP pages are a **state
// machine's screens** — views over one `pnpProvider` (nine when this was
// written), where the phase decides not just whether the page has data but
// *which page-sized tree it renders*. `PnpNotifier.build()` returns
// `AdminCheckingInternet`, which is the phase before any of them has anything
// to show.
//
// Since #1511 P1 the no-internet troubleshooting pages are a state machine of
// their own (`internetTroubleshootingProvider`) and no longer read `pnpProvider`;
// their scenes are at the bottom of this file, handed to
// `internetTroubleshootingOverrides()` instead.
//
// So a "fixture" here is a phase, and picking it is picking which of a view's
// branches is measured. Each state below records the branch it selects and why
// that branch is the widest one the view has — the same rule
// `page_surface_cases.dart` applies to every other page's fixture.

import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_night_mode_draft_state.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/models/troubleshooting_ending.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_band.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_flow_plan.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_ready_band.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_internet_settings_form.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_wan_connection_type.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/route/constants.dart';

// ---------------------------------------------------------------------------
// The router's Wi-Fi — what the wizard reads, and its steps' drafts begin at
// ---------------------------------------------------------------------------
//
// Since #1511 P4 the wizard's form is not on the flow's phase: each setting
// step has a draft, begun at the router read. So a fixture here is a
// `PnpWizardData`, handed to `pnpOverrides(state, router: …)`, and the plan
// it implies is on the composed `PnpState` below.

/// Unified mode: one SSID and one password across all bands, and a guest SSID.
///
/// `bands` is empty, so the main network is not split and the Wi-Fi step
/// renders its single unified `LayoutBlock`. The guest network is what gives
/// the wizard three steps — main Wi-Fi, guest Wi-Fi and Your Network, which is
/// always shown since #1734. [pnpNoGuestRouter] is the same router with no
/// guest SSID, a two-step wizard.
const pnpUnifiedRouter = PnpWizardData(
  main: PnpMainWifiSettings(
    ssid: 'Linksys-Unified',
    password: 'unified-password',
    ssidInstancePaths: ['Device.WiFi.SSID.1'],
    accessPointInstancePaths: ['Device.WiFi.AccessPoint.1'],
  ),
  guest: PnpGuestWifiSettings(
    enabled: true,
    ssid: 'Linksys-Unified-Guest',
    password: 'guest-password',
    ssidInstancePaths: ['Device.WiFi.SSID.4'],
    accessPointInstancePaths: ['Device.WiFi.AccessPoint.4'],
  ),
);

/// [pnpUnifiedRouter] with no guest SSID (#1734): main Wi-Fi, then Your
/// Network, so Save is on the second step.
const pnpNoGuestRouter = PnpWizardData(
    main: PnpMainWifiSettings(
  ssid: 'Linksys-Unified',
  password: 'unified-password',
  ssidInstancePaths: ['Device.WiFi.SSID.1'],
  accessPointInstancePaths: ['Device.WiFi.AccessPoint.1'],
));

/// Split mode: three main bands and two guest bands, each with its own SSID
/// and password.
///
/// The **widest** of the two modes and therefore the gate's fixture: a split
/// step emits one `LayoutBlock` per band, each holding a band label, an
/// `AppTextField` and an `AppPasswordInput` with its rule list — three times
/// the form the unified block is. `splitMode` is the router's fact, decided by
/// the read, so it is set here rather than derived from the names.
const pnpSplitRouter = PnpWizardData(
  main: PnpMainWifiSettings(
    // The unified fields still exist on a split router: they are the primary
    // SSID, which the wizard does not edit in split mode.
    ssid: 'Linksys-2.4G',
    password: 'band-password-24',
    bands: [
      PnpWifiBand(
        bandName: '2.4 GHz',
        frequency: '2.4GHz',
        ssid: 'Linksys-2.4G',
        password: 'band-password-24',
        ssidInstancePath: 'Device.WiFi.SSID.1',
        accessPointInstancePath: 'Device.WiFi.AccessPoint.1',
        radioPath: 'Device.WiFi.Radio.1',
      ),
      PnpWifiBand(
        bandName: '5 GHz',
        frequency: '5GHz',
        ssid: 'Linksys-5G',
        password: 'band-password-5',
        ssidInstancePath: 'Device.WiFi.SSID.2',
        accessPointInstancePath: 'Device.WiFi.AccessPoint.2',
        radioPath: 'Device.WiFi.Radio.2',
      ),
      PnpWifiBand(
        bandName: '6 GHz',
        frequency: '6GHz',
        ssid: 'Linksys-6G',
        password: 'band-password-6',
        ssidInstancePath: 'Device.WiFi.SSID.3',
        accessPointInstancePath: 'Device.WiFi.AccessPoint.3',
        radioPath: 'Device.WiFi.Radio.3',
      ),
    ],
    splitMode: true,
  ),
  guest: PnpGuestWifiSettings(
    enabled: true,
    ssid: 'Linksys-Guest-2.4G',
    password: 'guest-password-24',
    ssidInstancePaths: ['Device.WiFi.SSID.4', 'Device.WiFi.SSID.5'],
    accessPointInstancePaths: [
      'Device.WiFi.AccessPoint.4',
      'Device.WiFi.AccessPoint.5',
    ],
    bands: [
      PnpWifiBand(
        bandName: '2.4 GHz',
        frequency: '2.4GHz',
        ssid: 'Linksys-Guest-2.4G',
        password: 'guest-password-24',
        ssidInstancePath: 'Device.WiFi.SSID.4',
        accessPointInstancePath: 'Device.WiFi.AccessPoint.4',
        radioPath: 'Device.WiFi.Radio.1',
      ),
      PnpWifiBand(
        bandName: '5 GHz',
        frequency: '5GHz',
        ssid: 'Linksys-Guest-5G',
        password: 'guest-password-5',
        ssidInstancePath: 'Device.WiFi.SSID.5',
        accessPointInstancePath: 'Device.WiFi.AccessPoint.5',
        radioPath: 'Device.WiFi.Radio.2',
      ),
    ],
    splitMode: true,
  ),
);

/// The plan of a router with a guest SSID: Wi-Fi, guest, then Your Network.
const pnpPlanWithGuest = PnpFlowPlan(settingStepIds: ['wifi', 'guest']);

/// The plan for a router that has the Night Mode step too (#1901): it is the
/// last setting step, so its footer is Back beside Save.
const pnpPlanWithNightMode =
    PnpFlowPlan(settingStepIds: ['wifi', 'guest', 'night-mode']);

// ---------------------------------------------------------------------------
// Mesh nodes — what Your Network lists
// ---------------------------------------------------------------------------

/// Two nodes, a controller and an agent, so Your Network renders a list with a
/// divider and both role labels — the wider of its two shapes.
final pnpMeshNodes = <NodeEntity>[
  MasterNode(
    deviceId: '11:22:33:44:55:66',
    model: 'MR7500',
    manufacturer: 'Linksys',
    serialNumber: 'ABC123456',
    softwareVersion: '1.0.16.215118',
  ),
  SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:01',
    model: 'MX2000',
    manufacturer: 'Linksys',
    serialNumber: 'DEF789012',
    softwareVersion: '1.0.10.200000',
    backhaul: const BackhaulInfo(linkType: 'Wi-Fi', signalStrength: -50),
  ),
];

// ---------------------------------------------------------------------------
// WAN settings — what the two ISP forms prefill from
// ---------------------------------------------------------------------------

/// The router's current WAN settings, as `troubleshootingWanPrefillProvider`
/// answers them.
///
/// Both ISP forms prefill from this in `initState` and **only** from this:
/// `PnpPppoeView._prefill` and its `PnpStaticIpView` counterpart run only once
/// the prefill has a value. A fixture without it renders every field empty,
/// which is a narrower tree than any real user sees.
///
/// Two fields are load-bearing beyond their own text:
/// - `vlanEnabled` flips `PnpPppoeView._showVlan`, which adds the VLAN label and
///   field to the form.
/// - a non-empty `dnsServer1`/`dnsServer2` flips `PnpStaticIpView._showDns`,
///   which adds two more `AppIpv4TextField`s.
///
/// So this is the state that renders the *complete* form on both pages rather
/// than its collapsed default.
///
/// `connectionType` is required by the model and read by neither PnP form — both
/// look at the individual fields — so it carries the value that makes the rest of
/// the object coherent rather than one either form branches on.
const pnpCurrentWanSettings = UspInternetSettingsForm(
  connectionType: UspWanConnectionType.pppoe,
  pppUsername: 'subscriber@isp.example',
  pppPassword: 'ppp-password',
  vlanEnabled: true,
  vlanId: 201,
  staticIpAddress: '203.0.113.42',
  subnetMask: '255.255.255.0',
  defaultGateway: '203.0.113.1',
  dnsServer1: '203.0.113.10',
  dnsServer2: '203.0.113.11',
);

/// [pnpCurrentWanSettings] with WAN VLAN tagging off: the PPPoE form opens with
/// its VLAN row collapsed to "Add VLAN ID".
final pnpWanWithoutVlan = pnpCurrentWanSettings.copyWith(vlanEnabled: false);

/// [pnpCurrentWanSettings] tagged with VLAN 1, which the firmware takes and the
/// GUI's 3–4094 rule does not (issue #1754): the PPPoE form opens with the VLAN
/// ID in error and Save held.
final pnpWanVlanIdOutOfRange = pnpCurrentWanSettings.copyWith(vlanId: 1);

// ---------------------------------------------------------------------------
// Composed PnpStates — one per branch the gate measures
// ---------------------------------------------------------------------------

/// `AdminReadFailure` — the only phase `PnpEntryView` renders without a loader.
///
/// That view's other three branches are `_buildLoading` (a bare `AppLoader`) and
/// `_buildCheckingInternet` (an `AppCard` *containing* an `AppLoader`), so
/// `PageSurfaceCase.forbids`' blanket `AppLoader` rule — pinned for every case by
/// `page_surface_family_test.dart` — leaves exactly this one. It is also the
/// widest of the four: an icon, a wrapped message and a text button.
/// `code` is 9998 because that is the codegen fault `AdminReadFailure`'s own
/// doc comment names as the shape it carries — "required fields missing" from a
/// `Device.DeviceInfo.` read. Neither field reaches the UI (the view derives its
/// message from the phase), so they are here to make the state truthful rather
/// than to change a pixel.
const pnpAdminReadFailureState = PnpState(
  phase: AdminReadFailure(
    code: 9998,
    detail: 'Device.DeviceInfo. returned no parameters',
  ),
  serialNumber: 'SN-TEST',
);

/// `WizardConfiguring` — the wizard on its steps, with the plan of a router
/// with a guest SSID and two mesh nodes: three steps, and a Your Network with a
/// list. Handed to `pnpOverrides` with [pnpSplitRouter], the widest form a step
/// has. See [pnpSplitRouter] and [pnpMeshNodes] for why each is the wider
/// choice.
final pnpWizardConfiguringState = PnpState(
  phase: const WizardConfiguring(),
  plan: pnpPlanWithGuest,
  meshNodes: pnpMeshNodes,
  serialNumber: 'SN-TEST',
);

/// `WizardYourNetwork` — the flow on Your Network, after the save (#1511 P5):
/// the same plan and nodes as [pnpWizardConfiguringState], one phase later.
final pnpWizardYourNetworkState = pnpWizardConfiguringState.copyWith(
  phase: const WizardYourNetwork(
    ready: WizardWifiReady(ssid: 'Linksys-Home', password: 'home-password'),
  ),
);

/// The wizard on the Night Mode step, the save step of [pnpPlanWithNightMode]
/// (#1901).
final pnpWizardNightModeState =
    pnpWizardConfiguringState.copyWith(plan: pnpPlanWithNightMode);

/// The Night Mode step's draft at its longest line: on, on a schedule another
/// tool wrote that is not one window, so the line under the switch says the
/// router keeps it (#1901).
const pnpNightModeOnElsewhere = PnpNightModeSettings(
  on: true,
  routerHolds: NightModeSetting.unrepresentable(),
);

/// Your Network after a save whose Night Mode write failed and which carried
/// on with the Wi-Fi (#1901): the note above the nodes.
final pnpWizardYourNetworkNotSavedState = pnpWizardYourNetworkState.copyWith(
  plan: pnpPlanWithNightMode,
  stepsNotSaved: const ['night-mode'],
);

// ---------------------------------------------------------------------------
// The flow's status screens (#1554 §4), drawn by `PnpFlowFrameView`
// ---------------------------------------------------------------------------
//
// The wizard's other screens, added when it got its first golden suite. Everything
// above this line was written for the layout gate, where only the widest branch of
// each view is worth a fixture; a golden suite wants one per *picture*, which is a
// different set. Both now read from this file, which is the point — #1554 §4 folded
// the missing sweep cell in with the goldens precisely so the firmware phase's
// fixture is written once and used by both.
//
// **`PnpFlowFrameView` draws eight status screens for nine phases** (they were
// `PnpSetupView`'s until #1511 P4), and the mapping is what decides how many
// scenes belong here rather than how many phases exist:
// `WizardSaving` and `WizardSaved` both reach `_buildLoadingCard` with the save's
// copy and are pixel-identical, so one scene stands for two; `WizardCheckingFirmware`
// reaches the same card with its own copy since #1511 P5, so it has its own.
// `WizardWifiReady` is the opposite — one phase, two builders, chosen on
// `isSplitMode` — so it takes two.

/// `WizardSaving` — the card two phases share.
///
/// Stands in for `WizardSaved` too: both land on `_buildLoadingCard` with the
/// save's copy, so the two are the same tree and the same picture. A scene each
/// would be two identical goldens whose only difference is a name — and the
/// *reason* they are identical is worth stating somewhere, because the day one of
/// them grows its own copy is the day this scene stops covering it. That day came
/// for `WizardCheckingFirmware`, the third phase this used to stand for: see
/// [pnpWizardCheckingFirmwareState].
const pnpWizardSavingState = PnpState(
  phase: WizardSaving(),
  serialNumber: 'SN-TEST',
);

/// `WizardCheckingFirmware` — the loading card with the firmware check's copy.
///
/// Its own scene since #1511 P5, when the check moved from straight after the
/// save to after Your Network's Done and stopped sharing the save's copy.
const pnpWizardCheckingFirmwareState = PnpState(
  phase: WizardCheckingFirmware(),
  serialNumber: 'SN-TEST',
);

/// `WizardNeedsReconnect` — the one screen that asks the user to leave the app.
///
/// The SSID is on screen (`_buildReconnectView` prints it under the instruction), so
/// it is the field this scene exists to carry. `newPassword` is required by the model
/// and is *not* rendered here — the user is being asked to join a network they just
/// named, not shown its passphrase again.
const pnpWizardNeedsReconnectState = PnpState(
  phase: WizardNeedsReconnect(
    newSsid: 'Linksys-2.4G',
    newPassword: 'band-password-24',
  ),
  serialNumber: 'SN-TEST',
);

/// `WizardTestingReconnect` — the poll, with its attempt counter on screen.
///
/// **`5/5`, and the cap is measured rather than picked.** This phase has exactly one
/// producer — `PnpNotifier.testReconnect()`, whose `const maxAttempts = 5` — so
/// `attemptCount` is 1..5 and nothing else is reachable. The first draft of this
/// fixture said `7/10`, which is not a state this screen can be in: 10 is not the cap
/// (30 is, but that belongs to `ModemRestartCheckingInternet`, a different phase on a
/// different view) and 7 is past the end of the loop.
///
/// The last attempt rather than a middle one, because it is the only distinguished
/// value: the counter is interpolated in `lib`
/// (`'${checkingForInternet} ($attempt/$maxAttempts)'`), and with a single-digit cap
/// every one of the five renders the same width — so there is no "widest" to choose
/// and the thing worth photographing is a real reading of the sentence.
const pnpWizardTestingReconnectState = PnpState(
  phase: WizardTestingReconnect(attemptCount: 5, maxAttempts: 5),
  serialNumber: 'SN-TEST',
);

/// `WizardUpdatingFirmware` — the locked firmware stage (REQ-B2).
///
/// **Shared by the golden suite and the layout-gate case**, which is why it is here
/// and not in either. The screen renders `FirmwareInstallPhaseCard` — a linear
/// `AppLoader` with a percentage, which since ui_kit 3.3.2 is a real
/// `LinearProgressIndicator` — plus the version line and the shared 5–8 minute
/// warning note, and no button of any kind.
///
/// A **named** version: the empty-version variant drops one line and is pinned by
/// assertion in `pnp_flow_frame_view_test.dart`, so a fixture for it here would
/// buy a picture of the line above it.
///
/// The literal is deliberately not one the firmware fixtures use — `testActiveBank`'s
/// `1.0.16.26013014` or `testOtaInstance`'s `2.0.1.26091009`, in
/// `test/golden_test/page/firmware_update/fixtures/` — because nothing joins those to
/// this phase and a shared literal would read as if something did. (An earlier draft
/// also cited [pnpCurrentWanSettings] here, which carries no version at all: it is a
/// WAN form, so there was never anything to collide with.)
const pnpWizardUpdatingFirmwareState = PnpState(
  phase: WizardUpdatingFirmware(version: '1.0.17.220118'),
  serialNumber: 'SN-TEST',
);

/// `WizardWifiReady` in unified mode — one SSID and one passphrase.
///
/// `bands` empty is what selects `_buildCompleteUnifiedMode`: `isSplitMode` is
/// `bands.length > 1` rather than a stored flag, so this is not a field to set but a
/// list to leave alone.
const pnpWizardWifiReadyUnifiedState = PnpState(
  phase: WizardWifiReady(
    ssid: 'Linksys-Home',
    password: 'unified-password',
  ),
  serialNumber: 'SN-TEST',
);

/// `WizardWifiReady` in split mode — one credential row per band.
///
/// Three bands, matching [pnpSplitWifiConfig], because that is the configuration the
/// wizard would have just written and `_buildCompleteSplitMode` draws one
/// `_buildCredentialRow` per entry: three rows of a label, an SSID and a passphrase
/// is the taller of the two completion screens and the one that can run out of width.
///
/// `ssid`/`password` still carry the 2.4 GHz values rather than being blank. They are
/// unread in this branch, and a scene whose unread fields are empty is a scene that
/// cannot be re-pointed at the other branch to find out what reads them.
const pnpWizardWifiReadySplitState = PnpState(
  phase: WizardWifiReady(
    ssid: 'Linksys-2.4G',
    password: 'band-password-24',
    bands: [
      PnpWifiReadyBand(
        bandName: '2.4 GHz',
        ssid: 'Linksys-2.4G',
        password: 'band-password-24',
      ),
      PnpWifiReadyBand(
        bandName: '5 GHz',
        ssid: 'Linksys-5G',
        password: 'band-password-5',
      ),
      PnpWifiReadyBand(
        bandName: '6 GHz',
        ssid: 'Linksys-6G',
        password: 'band-password-6',
      ),
    ],
  ),
  serialNumber: 'SN-TEST',
);

/// `WizardError` — the wizard's Wi-Fi read failed, the way a read most often
/// does: the router did not answer. The screen localizes the error itself.
const pnpWizardErrorState = PnpState(
  phase: WizardError(error: NetworkError()),
  serialNumber: 'SN-TEST',
);

// ---------------------------------------------------------------------------
// The no-internet troubleshooting tree (#1511 P1)
// ---------------------------------------------------------------------------
//
// Its pages read `internetTroubleshootingProvider` and its WAN prefill, not
// `pnpProvider`. At rest the run is on `TroubleshootingNoInternet` — the state a
// default `internetTroubleshootingOverrides()` pins — so the only scene it needs
// is the WAN above and the caller's ending below.

/// PnP's ending, as the route layer hands it to the hub and to Auto-IPoE.
///
/// With a "continue without internet", because that is what PnP supplies and so
/// what renders the hub's "Log into router" button: an ending without one would
/// sweep a hub that is a button shorter than any PnP user sees.
const pnpTroubleshootingEndingScene = TroubleshootingEnding(
  exitLocation: RoutePath.pnp,
  continueWithoutInternet: _continueToDashboard,
);

Future<String> _continueToDashboard() async => RoutePath.uspDashboard;
