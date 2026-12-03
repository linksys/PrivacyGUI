import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/framework/empty_status.dart';
import 'package:privacy_gui/framework/preservable_contract.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_flow_plan.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_night_mode_draft_provider.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_providers.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_wifi_draft_provider.dart';
import 'package:privacy_gui/page/node_light/providers/night_mode_provider.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';

/// A setting step of the PnP wizard, as the flow sees it (#1511 P4).
///
/// The page side of the same step — its stepper label and its view — is in
/// `views/pnp_setting_step_pages.dart`, because a provider must not import a
/// view (constitution Article V §5.4). `pnp_setting_steps_provider_test.dart` keeps the
/// two lists naming the same steps in the same order.
class PnpSettingStep {
  const PnpSettingStep({
    required this.id,
    required this.includedFor,
    required this.draft,
    this.read,
    this.saveBeforeWifi,
  });

  /// The step's id: its stepper segment's identifier (the E2E suite reads
  /// `wifi` / `guest` / `network`) and its path under `/pnp/pnpConfig`.
  final String id;

  /// Whether the wizard has this step on [router] — asked once, when the plan
  /// is built, and never again (D2).
  final bool Function(PnpWizardData router) includedFor;

  /// The step's draft.
  final ProviderListenable<PnpStepDraft> draft;

  /// The step's own read, for a step whose settings are not on the Wi-Fi
  /// (#1901), or null for a step the wizard's Wi-Fi read covers.
  ///
  /// Run once, beside the Wi-Fi read, when the wizard initializes and before
  /// the plan is built; the step is in the plan only when it answers true and
  /// [includedFor] holds. What it read is where the step's draft begins from,
  /// so it reads into a provider the draft can read (an L1), not into the
  /// wizard's read: the shared read and write name no step but the Wi-Fi.
  /// Never throws: a read it cannot make is a router without the step. One
  /// that does not answer by `pnpOwnStepReadLimitProvider` counts the same.
  final Future<bool> Function(Ref ref)? read;

  /// The step's own write, or null for a step that goes out in the Wi-Fi SET.
  ///
  /// Sent before the Wi-Fi SET (#1511's spike S5, answered on #1901): any
  /// Wi-Fi write restarts every radio and can cut the browser off, so a write
  /// after it might never reach the router, and a write on another service
  /// cannot join the one Wi-Fi SET. Returns once the write has landed, or when
  /// there was nothing to write, and the flow then marks the step's draft
  /// saved. Throws a [ServiceError] when it fails; the flow carries on with the
  /// Wi-Fi and says which step was not saved, because a setting that is not
  /// the network must not stop setup (#1901).
  final Future<void> Function(Ref ref)? saveBeforeWifi;
}

/// The Wi-Fi step's id — also its stepper segment's identifier, and its path.
const kPnpWifiStepId = 'wifi';

/// The guest step's id. Named once: the save asks the plan for it to decide
/// whether to send the guest draft, and a rename here that the save did not
/// follow would leave guest edits unsent with no error (#1816 review).
const kPnpGuestStepId = 'guest';

/// The Night Mode step's id (#1901). Kebab-case, as an identifier must be
/// (constitution Article XVI §16.3): the stepper segment carries it.
const kPnpNightModeStepId = 'night-mode';

/// **The setting steps, in the order the wizard shows them.** A plain list:
/// adding a step before Save is one entry here, one in `pnpSettingStepPages`,
/// its draft and its view, and nothing in the shell, the stepper, the back
/// policy or the flow-level guard.
///
/// A step whose settings are on the Wi-Fi goes out in the one Wi-Fi SET, and
/// the save names those two drafts. A step on another USP service brings its
/// own [PnpSettingStep.read] and [PnpSettingStep.saveBeforeWifi], so neither
/// the wizard's read (`PnpWizardData`) nor its write (`PnpWifiWrite`) names it
/// (#1901, closing #1511's P6 gap): Night Mode is the first.
final kPnpSettingSteps = <PnpSettingStep>[
  PnpSettingStep(
    id: kPnpWifiStepId,
    includedFor: (_) => true,
    draft: pnpMainWifiDraftProvider.notifier,
  ),
  PnpSettingStep(
    id: kPnpGuestStepId,
    // No guest SSID on the router, no guest step.
    includedFor: (router) => router.guest != null,
    draft: pnpGuestWifiDraftProvider.notifier,
  ),
  PnpSettingStep(
    id: kPnpNightModeStepId,
    // Not on the Wi-Fi: its own read decides.
    includedFor: (_) => true,
    draft: pnpNightModeDraftProvider.notifier,
    read: _readNightMode,
    saveBeforeWifi: _saveNightMode,
  ),
];

/// Whether the router has a `night_mode_LED` row, read into the node lights'
/// L1, which the step's draft begins from (#1901).
///
/// Read fresh each time the wizard initializes, through the L1's `refresh`,
/// which joins the first read when that is still on its way. Not the L1's
/// `future` alone: a first read that failed stays failed in a provider that is
/// not autoDispose, so a wizard retried after a failed read would be told
/// "no step" for the rest of the session.
///
/// A router without `Device.LEDs`, or a read that failed, is a router without
/// the step. So is a failure outside the service, which is logged as the bug it
/// is: the step is not the network, and must not stop setup.
Future<bool> _readNightMode(Ref ref) async {
  try {
    await ref.read(nodeLightDataProvider.notifier).refresh();
    final lights = await ref.read(nodeLightDataProvider.future);
    return lights.nightMode != null;
  } on ServiceError catch (e) {
    logger.w('[PnP] node lights could not be read, so no Night Mode step: $e');
    return false;
  } catch (e, stack) {
    logger.e(
        '[PnP] reading the node lights failed outside the service, so no '
        'Night Mode step',
        error: e,
        stackTrace: stack);
    return false;
  }
}

/// The Night Mode step's write: #1900's, inside its mutation lock. Nothing
/// when the switch is where the router had it.
///
/// A save that landed but could not be read back has landed, so it is not a
/// failure here.
///
/// Its limit is #1900's `NightModeNotifier.saveTimeout` (60 s), after which it
/// fails with a [TimeoutError] and the flow goes on to the Wi-Fi. The lock does
/// not cancel the Sets it was running, so on a router that slow the last of
/// them can still go out after the Wi-Fi SET, into the radio restart; the step
/// is reported not saved, and the router may hold part of it. Accepted: a
/// router that takes a minute over a Get and three Sets is unlikely to take
/// the Wi-Fi write either.
Future<void> _saveNightMode(Ref ref) async {
  final target = ref.read(pnpNightModeDraftProvider.notifier).target;
  if (target == null) return;
  try {
    await ref.read(nightModeProvider.notifier).save(target);
  } on SavedButUnconfirmedError catch (e) {
    logger.w('[PnP] Night Mode saved, but not read back: $e');
  }
}

/// The plan for a wizard that read [router]: every step in [kPnpSettingSteps]
/// whose condition holds and whose own read, if it has one, did not leave it
/// out ([offRouter]), in the list's order.
PnpFlowPlan buildPnpFlowPlan(
  PnpWizardData router, {
  Set<String> offRouter = const {},
}) =>
    PnpFlowPlan(
      settingStepIds: [
        for (final step in kPnpSettingSteps)
          if (step.includedFor(router) && !offRouter.contains(step.id)) step.id,
      ],
    );

/// The step [id] names in [kPnpSettingSteps].
PnpSettingStep pnpSettingStep(String id) =>
    kPnpSettingSteps.firstWhere((step) => step.id == id);

/// The first of [plan]'s setting steps whose draft cannot be saved, or `null`
/// when every one can (#1816 review).
///
/// What both the back policy and the save ask: a step after this one opens
/// only once it is fixed, and nothing is written until it is. [draftOf] reads
/// a step's draft — `ref.read` in the flow, `container.read` in the route.
String? pnpFirstUnfinishedStepId(
  PnpFlowPlan plan,
  PnpStepDraft Function(ProviderListenable<PnpStepDraft> draft) draftOf,
) {
  for (final id in plan.settingStepIds) {
    if (!draftOf(pnpSettingStep(id).draft).isValid()) return id;
  }
  return null;
}

/// The flow-level guard on `/pnp/pnpConfig`: the drafts of every setting step
/// in the plan, taken together (#1511 P4).
///
/// The same idiom as the Wi-Fi page's `_WifiPageDirtyProxy`
/// (`usp_wifi_settings_provider.dart`). It is not what keeps the drafts alive
/// — the flow holds them — and the flow never reads it, which is what lets it
/// watch the flow's plan without a dependency cycle. Empty before the wizard
/// has a plan.
final pnpWizardDraftsProvider = Provider.autoDispose<PnpWizardDrafts>((ref) {
  final plan = ref.watch(pnpProvider.select((s) => s.plan));
  return PnpWizardDrafts([
    if (plan != null)
      for (final id in plan.settingStepIds) ref.watch(pnpSettingStep(id).draft),
  ]);
});

/// See [pnpWizardDraftsProvider].
class PnpWizardDrafts implements PreservableContract<EmptyStatus, EmptyStatus> {
  PnpWizardDrafts(this.drafts);

  final List<PnpStepDraft> drafts;

  @override
  bool isDirty() => drafts.any((d) => d.isDirty());

  @override
  void revert() {
    for (final d in drafts) {
      if (d.isDirty()) d.revert();
    }
  }

  @override
  Future<(EmptyStatus?, EmptyStatus?)> performFetch({
    bool forceRemote = false,
    bool updateStatusOnly = false,
  }) =>
      throw UnsupportedError('Route guard over the PnP drafts — not callable');

  @override
  Future<void> performSave() =>
      throw UnsupportedError('Route guard over the PnP drafts — not callable');
}
