import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/framework/preservable_notifier_mixin.dart';
import 'package:privacy_gui/page/firewall/models/firewall_feature_state.dart';
import 'package:privacy_gui/page/firewall/models/firewall_settings.dart';
import 'package:privacy_gui/page/firewall/models/firewall_status.dart';
import 'package:privacy_gui/page/firewall/models/firewall_ui_model.dart';
import 'package:privacy_gui/page/firewall/providers/firewall_data_provider.dart';
import 'package:privacy_gui/page/firewall/services/usp_firewall_service.dart';

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------

final uspFirewallProvider =
    AutoDisposeNotifierProvider<UspFirewallNotifier, FirewallFeatureState>(
  UspFirewallNotifier.new,
);

// ---------------------------------------------------------------------------
// Notifier
// ---------------------------------------------------------------------------

class UspFirewallNotifier extends AutoDisposeNotifier<FirewallFeatureState>
    with
        PreservableAutoDisposeNotifierMixin<FirewallSettings, FirewallStatus,
            FirewallFeatureState> {
  UspFirewallService get _svc => ref.read(uspFirewallServiceProvider);

  /// The rules from the same read as the page's model and its
  /// [FirewallStatus.lockedSwitches]. A save writes against these, never a
  /// later refresh of `firewallDataProvider`: if the two disagreed, a switch
  /// shown unlocked could be skipped without a word (#1611).
  FirewallRuleContext _rules = FirewallRuleContext.empty;

  @override
  FirewallFeatureState build() {
    // Synchronous build with loading state; async fetch follows immediately.
    Future.microtask(() => fetch());
    return FirewallFeatureState.initial();
  }

  // ---------------------------------------------------------------------------
  // performFetch — required by PreservableAutoDisposeNotifierMixin
  // ---------------------------------------------------------------------------

  @override
  Future<(FirewallSettings?, FirewallStatus?)> performFetch({
    bool forceRemote = false,
    bool updateStatusOnly = false,
  }) async {
    try {
      // Clone data from the shared data provider (read, not watch).
      final data = await ref.read(firewallDataProvider.future);

      final uiModel = data.firewallModel;
      final ruleContext = data.ruleContext;

      // Without a single named rule every toggle would show a default the
      // router never reported (#1611).
      if (ruleContext.isEmpty) {
        throw const ResourceNotFoundError(
          detail: 'No known firewall rule on the router',
        );
      }

      _rules = ruleContext;
      logger.d('[USP][Firewall]: Fetched — '
          'spiV4: ${uiModel.isIPv4FirewallEnabled}, '
          'spiV6: ${uiModel.isIPv6FirewallEnabled}');

      return (
        FirewallSettings(model: uiModel),
        FirewallStatus(
          isLoading: false,
          lockedSwitches: ruleContext.lockedSwitches,
        ),
      );
    } on ServiceError catch (e) {
      logger.e('[USP][Firewall]: Fetch failed', error: e);
      return (
        null,
        FirewallStatus(isLoading: false, error: e),
      );
    }
  }

  /// A save that wrote part of itself reads the router again before its error
  /// reaches the page. The service writes every changed rule in one batch, and
  /// the router can apply some of them (#1991). Without the read the page stays
  /// on the edit, and the next save is computed against a snapshot the router
  /// no longer matches.
  ///
  /// A save that wrote nothing keeps the user's edit for a retry. Same rule as
  /// DMZ and port forwarding.
  @override
  Future<FirewallFeatureState> save() =>
      saveReadingBackAfterPartialWrite(super.save);

  // ---------------------------------------------------------------------------
  // performSave — required by PreservableAutoDisposeNotifierMixin
  // ---------------------------------------------------------------------------

  @override
  Future<void> performSave() async {
    state = state.copyWith(
      status: state.status.copyWith(isSaving: true),
    );

    try {
      final settings = state.settings.current;

      await ref.read(mutationGateProvider).withLock(() async {
        final count = await _svc.save(
          original: state.settings.original.model,
          pending: settings.model,
          context: _rules,
        );

        logger.d('[USP][Firewall]: Saved — $count rules updated');
      });

      // Force data provider to re-fetch so dashboard card updates too.
      ref.invalidate(firewallDataProvider);
    } on ServiceError catch (e) {
      logger.e('[USP][Firewall]: Save failed', error: e);
      // Some rules changed on the router. performFetch reads the L1 cache, so
      // the read-back in save() sees them only once the cache is dropped; the
      // dashboard card re-reads too.
      // #2169 transition: the USP type until the service throws the neutral
      // one.
      if (e is WritePartlyRefusedError || e is UspPartialFailureError) {
        ref.invalidate(firewallDataProvider);
      }
      rethrow;
    } finally {
      state = state.copyWith(
        status: state.status.copyWith(isSaving: false),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // UI Mutation (synchronous — no network call)
  // ---------------------------------------------------------------------------

  /// Update a single firewall toggle.
  void updateSetting(FirewallUIModel Function(FirewallUIModel) updater) {
    final current = state.settings.current;
    state = state.copyWith(
      settings: state.settings.update(
        current.copyWith(model: updater(current.model)),
      ),
    );
  }
}
