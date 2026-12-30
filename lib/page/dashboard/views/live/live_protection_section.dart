import 'package:flutter/material.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The Wi‑Fi devices online now, the list Instant Privacy allows when it is
/// turned on from Live's drawer, as its page prefills it.
List<String> liveOnlineWifiMacs(Iterable<ClientDevice> devices) => [
      for (final device in devices)
        if (device.isActive && device.isWifi) device.mac,
    ];

/// The protection in force (#2180, decision 4), in Live's drawer (#2202): its
/// state and count, the Instant Privacy switch, and the way to each page. It
/// was a popup from a button on the map, which the drawer took the place of.
///
/// The count is read from the filter, the router's list, so it is complete:
/// the map draws a blocked device only while the router keeps its Hosts row.
class LiveProtectionSection extends StatelessWidget {
  const LiveProtectionSection({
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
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
