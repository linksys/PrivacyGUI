import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_draft_state.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';

/// What the PnP flow needs from a setting step's draft, whatever the step
/// edits (#1511 P4): beginning at what the router reported, whether it
/// changed, putting it back, and recording that it was saved.
///
/// **Not `PreservableAutoDisposeNotifierMixin`, on purpose.** A draft's state is
/// a `FeatureState` over a `Preservable`, like every L2 working copy, but a
/// draft never reads the router and never saves on its own — the flow does both,
/// once, for every step — so the mixin's fetch/save template would have
/// nothing to run: two template methods that throw, and a status that can carry
/// no read error, which `has_service_error_roster_test.dart` rightly refuses for
/// any notifier using the mixin. The last three methods below are one line
/// each on the draft's `Preservable`. What the route guards with is the
/// flow-level guard over the drafts, `pnpWizardDraftsProvider`, a
/// `PreservableContract`. Constitution Article IV §4.2 records this as the
/// exception for the steps of a flow that saves once.
///
/// **The flow begins the drafts; a draft never reads the flow.** The flow reads
/// the drafts when it saves, so a draft that also read the flow would be a
/// dependency cycle, which Riverpod refuses.
abstract interface class PnpStepDraft {
  /// Starts the draft at its part of [router], unedited — or, for a step with
  /// a read of its own (`PnpSettingStep.read`), at what that read left in its
  /// provider, ignoring [router].
  void begin(PnpWizardData router);

  /// Whether what the step holds can be saved — what its page asks before it
  /// enables Next or Save.
  ///
  /// On the draft, not only on the page (#1816 review): a step is a route, so a
  /// later step can be reached without this one's Next — the browser's Forward
  /// after a Back, or a typed URL — and the flow must not write a step whose
  /// page would have refused it. The back policy sends the user to the first
  /// step that is not, and `saveChanges()` refuses to write while one is not.
  bool isValid();

  bool isDirty();
  void revert();
  void markAsSaved();
}

/// The Wi-Fi step's draft (#1511 P4).
///
/// `autoDispose`, and held by the flow from the moment it begins the draft:
/// `PnpNotifier` listens to every draft in its plan, so a draft lives exactly
/// as long as the flow does. A step's own page is unmounted as soon as the user
/// moves to the next step, and its edits must not go with it.
final pnpMainWifiDraftProvider = NotifierProvider.autoDispose<
    PnpMainWifiDraftNotifier, PnpMainWifiDraftState>(
  PnpMainWifiDraftNotifier.new,
);

/// The guest step's draft. Built only when the plan has a guest step.
final pnpGuestWifiDraftProvider = NotifierProvider.autoDispose<
    PnpGuestWifiDraftNotifier, PnpGuestWifiDraftState>(
  PnpGuestWifiDraftNotifier.new,
);

const _noMain = PnpMainWifiSettings(ssid: '', password: '');
const _noGuest = PnpGuestWifiSettings(enabled: false, ssid: '', password: '');

class PnpMainWifiDraftNotifier
    extends AutoDisposeNotifier<PnpMainWifiDraftState> implements PnpStepDraft {
  /// Empty until the flow begins it.
  @override
  PnpMainWifiDraftState build() => PnpMainWifiDraftState.from(_noMain);

  @override
  void begin(PnpWizardData router) =>
      state = PnpMainWifiDraftState.from(router.main);

  @override
  bool isValid() => state.current.passwordsAccepted;

  @override
  bool isDirty() => state.isDirty;

  @override
  void revert() => state = state.copyWith(
      settings: state.settings.copyWith(current: state.settings.original));

  @override
  void markAsSaved() =>
      state = state.copyWith(settings: state.settings.saved());

  void setSsid(String ssid) => _edit((s) => s.copyWith(ssid: ssid));

  void setPassword(String password) =>
      _edit((s) => s.copyWith(password: password));

  void setBandSsid(String ssidInstancePath, String ssid) =>
      _edit((s) => s.withBand(ssidInstancePath, ssid: ssid));

  void setBandPassword(String ssidInstancePath, String password) =>
      _edit((s) => s.withBand(ssidInstancePath, password: password));

  void _edit(PnpMainWifiSettings Function(PnpMainWifiSettings) change) =>
      state = state.copyWith(
        settings: state.settings.update(change(state.settings.current)),
      );
}

class PnpGuestWifiDraftNotifier
    extends AutoDisposeNotifier<PnpGuestWifiDraftState>
    implements PnpStepDraft {
  /// Empty until the flow begins it.
  @override
  PnpGuestWifiDraftState build() => PnpGuestWifiDraftState.from(_noGuest);

  /// Begins at the router's guest network. Only the plan's steps are begun, so
  /// a router without one never reaches here.
  @override
  void begin(PnpWizardData router) =>
      state = PnpGuestWifiDraftState.from(router.guest ?? _noGuest);

  @override
  bool isValid() => state.current.passwordsAccepted;

  @override
  bool isDirty() => state.isDirty;

  @override
  void revert() => state = state.copyWith(
      settings: state.settings.copyWith(current: state.settings.original));

  @override
  void markAsSaved() =>
      state = state.copyWith(settings: state.settings.saved());

  void setEnabled(bool enabled) => _edit((s) => s.copyWith(enabled: enabled));

  void setSsid(String ssid) => _edit((s) => s.copyWith(ssid: ssid));

  void setPassword(String password) =>
      _edit((s) => s.copyWith(password: password));

  void setBandSsid(String ssidInstancePath, String ssid) =>
      _edit((s) => s.withBand(ssidInstancePath, ssid: ssid));

  void setBandPassword(String ssidInstancePath, String password) =>
      _edit((s) => s.withBand(ssidInstancePath, password: password));

  void _edit(PnpGuestWifiSettings Function(PnpGuestWifiSettings) change) =>
      state = state.copyWith(
        settings: state.settings.update(change(state.settings.current)),
      );
}
