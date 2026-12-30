import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/page/_shared/components/visible_tooltip.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/views/instant_privacy_switch_flow.dart';
import 'package:privacy_gui/page/wifi_settings/views/usp_wifi_settings_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The map's button for the MAC filter in force (#2180, decision 4), beside
/// the search's filter button: one button that opens a popup, as the filter
/// is. Not there on firmware without the filter.
class LiveProtectionButton extends ConsumerStatefulWidget {
  const LiveProtectionButton({super.key});

  /// The popup's width where the screen has room for it.
  static const popupWidth = 360.0;

  @override
  ConsumerState<LiveProtectionButton> createState() =>
      _LiveProtectionButtonState();
}

class _LiveProtectionButtonState extends ConsumerState<LiveProtectionButton> {
  final _popup = AppPopupController();

  void _toggle() => _popup.isOpen ? _popup.close() : _popup.open();

  /// The switch, confirmed and run from this button's context rather than the
  /// popup's, which closes first.
  void _setInstantPrivacy(bool on, MacFilterData filter) {
    _popup.close();
    confirmAndSetInstantPrivacy(
      context,
      ref,
      on: on,
      filter: filter,
      onlineWifiMacs: liveOnlineWifiMacs(
        ref.read(devicesDataProvider).valueOrNull?.clientDevices ?? const [],
      ),
    );
  }

  void _open(String name, {Map<String, String> query = const {}}) {
    _popup.close();
    context.pushNamed(name, queryParameters: query);
  }

  @override
  Widget build(BuildContext context) {
    if (!ref
        .watch(deviceCapabilitiesProvider)
        .has(DeviceCapability.wifiMacFilter)) {
      return const SizedBox.shrink();
    }
    // The session's filter, the one copy every surface reads (2026-12-29).
    final filter = ref.watch(macFilterDataProvider).valueOrNull;
    final on = filter != null && filter.mode != MacFilterMode.disabled;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppGap.sm(),
        AppPopupButton(
          controller: _popup,
          maxWidth: LiveProtectionButton.popupWidth,
          maxHeight: 520,
          button: withVisibleTooltip(
              loc(context).liveProtection,
              AppIconButton(
                icon: Icon(on ? Icons.shield : Icons.shield_outlined),
                identifier: 'dashboard-live-protection',
                tooltip: loc(context).liveProtection,
                styleVariant: ButtonStyleVariant.text,
                onTap: _toggle,
              )),
          builder: (_) => LiveProtectionPopup(
            filter: filter,
            onInstantPrivacy:
                filter == null ? null : (on) => _setInstantPrivacy(on, filter),
            onOpenMacFilter: () => _open(RouteNamed.uspWifiSettings,
                query: {'tab': '${UspWifiSettingsView.macFilterTab}'}),
            onOpenInstantPrivacy: () => _open(RouteNamed.uspInstantPrivacy),
          ),
        ),
      ],
    );
  }
}

/// The Wi‑Fi devices online now, the list Instant Privacy allows when it is
/// turned on from the popup, as its page prefills it.
List<String> liveOnlineWifiMacs(Iterable<ClientDevice> devices) => [
      for (final device in devices)
        if (device.isActive && device.isWifi) device.mac,
    ];

/// What the protection button opens (#2180, decision 4): the protection in
/// force and its count, the Instant Privacy switch, and the way to each page.
///
/// The count is read from the filter, the router's list, so it is complete:
/// the map draws a blocked device only while the router keeps its Hosts row.
class LiveProtectionPopup extends StatelessWidget {
  const LiveProtectionPopup({
    super.key,
    required this.filter,
    required this.onInstantPrivacy,
    required this.onOpenMacFilter,
    required this.onOpenInstantPrivacy,
  });

  /// The filter in force; null until it is read.
  final MacFilterData? filter;

  /// The switch set on or off. Null until the filter is read.
  final ValueChanged<bool>? onInstantPrivacy;

  final VoidCallback onOpenMacFilter;
  final VoidCallback onOpenInstantPrivacy;

  @override
  Widget build(BuildContext context) {
    final l = loc(context);
    final filter = this.filter;
    final state = switch (filter?.mode) {
      null => null,
      MacFilterMode.disabled => l.liveProtectionOff,
      MacFilterMode.deny =>
        l.liveProtectionBlockedCount(l.macFilter, filter!.macs.length),
      MacFilterMode.allow =>
        l.liveProtectionAllowedCount(l.instantPrivacy, filter!.macs.length),
    };
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppText.titleSmall(l.liveProtection),
          if (state != null) ...[
            AppGap.xs(),
            Semantics(
              identifier: 'dashboard-live-protection-state',
              child: AppText.bodyMedium(state),
            ),
          ],
          AppGap.md(),
          Row(
            children: [
              Expanded(child: AppText.bodyMedium(l.instantPrivacy)),
              AppGap.sm(),
              AppSwitch(
                value: filter?.mode == MacFilterMode.allow,
                identifier: 'dashboard-live-protection-instant-privacy',
                semanticLabel: l.instantPrivacy,
                onChanged: onInstantPrivacy,
              ),
            ],
          ),
          AppGap.sm(),
          // The way to each page: a whole row whose name wraps (a list tile
          // cuts a title at one line by default), with the chevron a tappable
          // row carries. A text button cut a long name.
          AppListTile(
            identifier: 'dashboard-live-protection-open-mac-filter',
            title: AppText.bodyMedium(l.macFilter, maxLines: 3),
            trailing: const Icon(Icons.chevron_right),
            onTap: onOpenMacFilter,
          ),
          AppListTile(
            identifier: 'dashboard-live-protection-open-instant-privacy',
            title: AppText.bodyMedium(l.instantPrivacy, maxLines: 3),
            trailing: const Icon(Icons.chevron_right),
            onTap: onOpenInstantPrivacy,
          ),
        ],
      ),
    );
  }
}
