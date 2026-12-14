import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/components/ui_kit_page_view.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_notifier.dart';
import 'package:privacy_gui/page/mac_filter/views/mac_filter_tab.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/page/shell/usp_top_bar.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_advanced_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_settings_provider.dart';
import 'package:privacy_gui/page/wifi_settings/views/helpers/wifi_save_error_localization.dart';
import 'package:privacy_gui/page/wifi_settings/views/tabs/wifi_advanced_tab.dart';
import 'package:privacy_gui/page/wifi_settings/views/tabs/wifi_list_tab.dart';
import 'package:privacy_gui/page/wifi_settings/views/wifi_write_with_recovery.dart';

class UspWifiSettingsView extends ConsumerStatefulWidget {
  /// How many tabs this page has. Shared with the `clamp` below so the two
  /// cannot drift: adding a tab without widening the clamp would pin `?tab=3`
  /// to tab 2 silently, and `initialTab` is an `int` behind that clamp, so
  /// every wrong value is a legal one.
  ///
  /// The most this page can have. MAC Filtering (#1636) is shown only on firmware
  /// that serves the filter (#1635), so the tabs actually built are
  /// [tabCount] or one fewer; `?tab=2` on a device without it clamps to the last
  /// tab it does have.
  static const tabCount = 3;

  /// The MAC Filtering tab's index, for `?tab=` deep links.
  static const macFilterTab = 2;

  /// Which tab this page opens on: 0 = WiFi list, 1 = Advanced,
  /// 2 = MAC Filtering.
  ///
  /// Supplied by the route from `?tab=N` and clamped in [initState], so an
  /// out-of-range deep link opens the WiFi tab rather than throwing.
  ///
  /// Read **once, at mount**. A second navigation to this route with a different
  /// `?tab=` reuses this `State`, so `initState` does not run again and the tab
  /// does not move — the URL says one tab and the page shows another. Every
  /// caller today arrives from outside the page, so it has not bitten; a card
  /// deep-linking to a tab of the page the user is already on would need a
  /// `didUpdateWidget`. `usp_statistics_view` has the same shape.
  final int initialTab;

  const UspWifiSettingsView({super.key, this.initialTab = 0});

  @override
  ConsumerState<UspWifiSettingsView> createState() =>
      _UspWifiSettingsViewState();
}

class _UspWifiSettingsViewState extends ConsumerState<UspWifiSettingsView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late int _previousTabIndex;

  /// Whether the MAC Filtering tab is built. Read once at mount: capabilities are
  /// resolved at login and fixed for the session, so the tab set cannot change
  /// under a mounted page.
  late final bool _hasMacFilter;

  int get _tabs => _hasMacFilter
      ? UspWifiSettingsView.tabCount
      : UspWifiSettingsView.tabCount - 1;

  // Tab labels are now localized in the build method

  @override
  void initState() {
    super.initState();
    _hasMacFilter = ref
        .read(deviceCapabilitiesProvider)
        .has(DeviceCapability.wifiMacFilter);
    _tabController = TabController(
      length: _tabs,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, _tabs - 1),
    );
    // Read the index back off the controller rather than from `initialTab`:
    // the dirty guard below compares against the tab being *left*, so seeding
    // this with 0 while the controller opened on 1 would check the WiFi tab's
    // dirty state on the way out of Advanced.
    _previousTabIndex = _tabController.index;
    _tabController.addListener(_handleTabChange);
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    super.dispose();
  }

  /// Guards against switching tabs with unsaved changes.
  /// Checks the **leaving** tab's dirty state independently.
  Future<void> _handleTabChange() async {
    if (!_tabController.indexIsChanging) return;

    final leavingTab = _previousTabIndex;
    final isDirty = switch (leavingTab) {
      0 => ref.read(uspWifiSettingsProvider.notifier).isDirty(),
      1 => ref.read(uspWifiAdvancedProvider.notifier).isDirty(),
      UspWifiSettingsView.macFilterTab =>
        ref.read(uspMacFilterProvider.notifier).isDirty(),
      _ => false,
    };

    if (!isDirty) {
      _previousTabIndex = _tabController.index;
      return;
    }

    final confirmed = await showUnsavedAlert(context);
    if (!mounted) return;

    if (confirmed == true) {
      // Discard changes and allow tab switch.
      switch (leavingTab) {
        case 0:
          ref.read(uspWifiSettingsProvider.notifier).revert();
        case 1:
          ref.read(uspWifiAdvancedProvider.notifier).revert();
        case UspWifiSettingsView.macFilterTab:
          ref.read(uspMacFilterProvider.notifier).revert();
      }
    } else {
      // Cancel — snap back to previous tab.
      _tabController.index = _previousTabIndex;
      return;
    }
    _previousTabIndex = _tabController.index;
  }

  @override
  Widget build(BuildContext context) {
    // Watch both providers so bottom bar rebuilds on dirty state changes.
    ref.watch(uspWifiSettingsProvider);
    ref.watch(uspWifiAdvancedProvider);
    if (_hasMacFilter) ref.watch(uspMacFilterProvider);

    return UiKitPageView.withSliver(
      title: loc(context).menuWifiSettings,
      topbar: const PreferredSize(
        preferredSize: Size.fromHeight(64),
        child: UspTopBar(),
      ),
      showAppBarBorder: false,
      showTabBorder: false,
      backFallback: RouteNamed.uspMenu,
      onRefresh: () => _onRefresh(),
      bottomBar: _buildBottomBar(context, ref),
      tabController: _tabController,
      tabs: [
        Tab(text: loc(context).wifi),
        Tab(text: loc(context).advanced),
        if (_hasMacFilter) Tab(text: loc(context).macFilter),
      ],
      tabContentViews: [
        const UspWifiListTab(),
        const UspWifiAdvancedTab(),
        if (_hasMacFilter) const MacFilterTab(),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom Bar — shows Save + Cancel for the active tab when dirty
  // ---------------------------------------------------------------------------

  UiKitBottomBarConfig? _buildBottomBar(BuildContext context, WidgetRef ref) {
    final activeTab = _tabController.index;

    switch (activeTab) {
      case 0:
        final state = ref.read(uspWifiSettingsProvider);
        if (!state.isDirty) return null;
        return UiKitBottomBarConfig(
          positiveLabel: loc(context).save,
          isPositiveEnabled: state.canSave && !state.status.isSaving,
          onPositiveTap: () => _onSave(context, ref),
          onNegativeTap: () =>
              ref.read(uspWifiSettingsProvider.notifier).revert(),
        );
      case 1:
        final state = ref.read(uspWifiAdvancedProvider);
        if (!state.isDirty) return null;
        return UiKitBottomBarConfig(
          positiveLabel: loc(context).save,
          isPositiveEnabled: !state.status.isSaving,
          onPositiveTap: () => _onSave(context, ref),
          onNegativeTap: () =>
              ref.read(uspWifiAdvancedProvider.notifier).revert(),
        );
      case UspWifiSettingsView.macFilterTab:
        return macFilterBottomBar(context, ref);
      default:
        return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Refresh
  // ---------------------------------------------------------------------------

  Future<void> _onRefresh() {
    final activeTab = _tabController.index;
    return switch (activeTab) {
      0 => ref
          .read(uspWifiSettingsProvider.notifier)
          .fetch(forceRemote: true)
          .then((_) {}),
      1 => ref.read(uspWifiAdvancedProvider.notifier).refresh().then((_) {}),
      UspWifiSettingsView.macFilterTab => ref
          .read(uspMacFilterProvider.notifier)
          .fetch(forceRemote: true)
          .then((_) {}),
      _ => Future.value(),
    };
  }

  // ---------------------------------------------------------------------------
  // Save
  // ---------------------------------------------------------------------------

  /// The tab's save, as one Wi-Fi write under one recovery — see
  /// [runWifiWriteWithRecovery].
  Future<void> _onSave(BuildContext context, WidgetRef ref) async {
    final activeTab = _tabController.index;
    // MAC Filtering saves through its own flow (`macFilterBottomBar`), which
    // confirms overriding Instant Privacy and has no Wi-Fi reconnect step.
    if (activeTab != 0 && activeTab != 1) return;

    // A guest/main SSID clash is refused before the save starts (#2058): no
    // "applying changes" dialog, and nothing sent.
    if (activeTab == 0) {
      final clash =
          ref.read(uspWifiSettingsProvider.notifier).ssidConflictBeforeSave();
      if (clash != null) {
        showSaveErrorSnackBar(context, clash, localize: localizeWifiSaveError);
        return;
      }
    }

    // Read before the save: once it lands the tab is clean and would say no.
    // Every WiFi-tab write restarts the radios; on Advanced an MLO or DFS
    // change does (#1692), and a steering-only save is applied without dropping
    // the browser, so there is no reconnect to wait for and no recovery to
    // enter (#1661).
    final restartsRadios =
        activeTab == 0 || ref.read(uspWifiAdvancedProvider).restartsWifi;
    if (!restartsRadios) {
      try {
        await doSomethingWithSpinner(
            context, ref.read(uspWifiAdvancedProvider.notifier).save());
        if (context.mounted) {
          showSuccessSnackBar(context, loc(context).wifiSettingsSaved);
        }
      } on ServiceError catch (e) {
        if (context.mounted) {
          showSaveErrorSnackBar(context, e);
        }
      }
      return;
    }

    await runWifiWriteWithRecovery(
      context,
      ref,
      successMessage: loc(context).wifiSettingsSaved,
      // The router's own refusal of a clash reads as the same message.
      localizeError: localizeWifiSaveError,
      write: () async {
        if (activeTab == 1) {
          final advanced = ref.read(uspWifiAdvancedProvider.notifier);
          await advanced.save();
          return WifiWriteConfirmed(readBack: advanced.readBackAfterRecovery);
        }
        final wifi = ref.read(uspWifiSettingsProvider.notifier);
        await wifi.save();
        // Only this tab's save can leave the router away: a rename moves the
        // browser off the network it is on. Either way the form is read back
        // only once the router is back (#1212).
        return wifi.awaitsRouterRecovery
            ? WifiWriteAwaitsRouter(wifi.confirmAfterRecovery)
            : WifiWriteConfirmed(readBack: wifi.readBackAfterRecovery);
      },
    );
  }
}
