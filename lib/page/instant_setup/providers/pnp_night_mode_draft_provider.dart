import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_night_mode_draft_state.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_wifi_draft_provider.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';

/// The Night Mode step's draft (#1901). Built only when the plan has the step.
///
/// `autoDispose`, held by the flow like the Wi-Fi drafts
/// (`pnpMainWifiDraftProvider`).
final pnpNightModeDraftProvider = NotifierProvider.autoDispose<
    PnpNightModeDraftNotifier, PnpNightModeDraftState>(
  PnpNightModeDraftNotifier.new,
);

/// One switch, as in 1.0: night mode on or off (#1901).
///
/// The hours are not edited here: on means 8 PM → 8 AM, and the router's
/// node detail page changes them later (#1900).
class PnpNightModeDraftNotifier
    extends AutoDisposeNotifier<PnpNightModeDraftState>
    implements PnpStepDraft {
  /// Off until the flow begins it.
  @override
  PnpNightModeDraftState build() =>
      PnpNightModeDraftState.from(const PnpNightModeSettings(on: false));

  /// Begins at the night mode the router holds.
  ///
  /// Read from the node lights' L1, which the step's own read filled before
  /// the plan was built (`kPnpSettingSteps`); [router], the Wi-Fi read,
  /// carries none of it. The router's state, not "off": a router out of the
  /// box can already have night mode on, from its hardware switch's position
  /// (FWDEV#244) or from an earlier configuration, and a switch shown off over
  /// it would turn it off on Save with the user never having touched it.
  ///
  /// On when night mode is enabled and keeps some hour dark. Enabled with no
  /// dark hour reads off: the lights work as usual all day, which is what off
  /// says. Enabled on ranges that are not a schedule the firmware accepts reads
  /// on, since which hours are dark cannot be told.
  @override
  void begin(PnpWizardData router) {
    final light = ref.read(nodeLightDataProvider).valueOrNull?.nightMode;
    state = PnpNightModeDraftState.from(PnpNightModeSettings(
      on: light != null &&
          light.enabled &&
          (darkHoursOf(light.ranges)?.contains(true) ?? true),
      routerHolds: light == null ? null : NightModeSetting.of(light),
    ));
  }

  /// A switch is always a value Save can write.
  @override
  bool isValid() => true;

  @override
  bool isDirty() => state.isDirty;

  @override
  void revert() => state = state.copyWith(
      settings: state.settings.copyWith(current: state.settings.original));

  /// The switch as the router now holds it, once [target] was written: a later
  /// edit is measured against what was written rather than against the first
  /// read, and the summary line describes the written setting. Without the
  /// first, a save whose Wi-Fi write failed would leave the step dirty against
  /// the first read, and the user switching it back there would write nothing
  /// while the router keeps what the step wrote. Nothing changes but the
  /// baseline when the switch is where the router had it.
  @override
  void markAsSaved() {
    final written = target;
    state = PnpNightModeDraftState.from(PnpNightModeSettings(
      on: state.current.on,
      routerHolds: written ?? state.settings.original.routerHolds,
    ));
  }

  void setOn(bool on) => state = state.copyWith(
      settings: state.settings.update(state.current.copyWith(on: on)));

  /// What saving the step writes, or null when the switch is where the router
  /// had it, so nothing is written.
  ///
  /// Turned on: the 1.0 window, 8 PM → 8 AM (#1901). Turned off: night mode
  /// off, the lights normal all day.
  NightModeSetting? get target {
    if (!state.isDirty) return null;
    return state.current.on
        ? const NightModeSetting.scheduled(NightModeWindow.byDefault)
        : const NightModeSetting.on();
  }
}
