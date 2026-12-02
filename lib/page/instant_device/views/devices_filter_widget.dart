import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_provider.dart';
import 'package:privacy_gui/core/utils/extension.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/instant_device/_instant_device.dart';
import 'package:privacy_gui/page/instant_device/views/device_list_widget.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_list_provider.dart';
import 'package:privacy_gui/util/extensions.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacy_gui/core/utils/devices.dart';
import 'package:privacygui_widgets/widgets/panel/general_section.dart';

/// The key of a connection status chip (constitution 11.3).
String connectionFilterIdentifierKey(bool online) =>
    online ? 'online' : 'offline';

/// The key of a "connected via" chip (constitution 11.3): the node's MAC
/// through [macIdentifierKey], or, for a node that the router reports no MAC
/// for, its ID through [identifierSlug]. The chip of the devices whose node
/// is not known has no node, and no node ID: its key is `unknown`.
String nodeFilterIdentifierKey(String nodeId, String nodeMac) {
  if (nodeId.isEmpty) return 'unknown';
  final mac = macIdentifierKey(nodeMac);
  return mac.isNotEmpty ? mac : identifierSlug(nodeId);
}

/// The key of a Wi-Fi name's chip (constitution 11.3): an ASCII [ssid]
/// through [identifierSlug], `my-wi-fi-5g` for `My Wi-Fi 5G`. A name with a
/// non-ASCII character, such as `家裡5G`, or one that [identifierSlug] leaves
/// nothing of, is its UTF-8 bytes in hex instead: [identifierSlug] keeps only
/// the Latin letters and digits, which two such names on one router can
/// share. A name that is empty, as the guest network's is when the router
/// reports none, is `none`.
String wifiFilterIdentifierKey(String ssid) {
  if (ssid.isEmpty) return 'none';
  final slug = identifierSlug(ssid);
  final ascii = ssid.codeUnits.every((unit) => unit < 0x80);
  return ascii && slug.isNotEmpty
      ? slug
      : utf8
          .encode(ssid)
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
}

/// The device filters that Instant Devices, DHCP Reservations and Node Detail
/// show. Its identifiers are its own, `device-filter-…`, whichever page shows
/// it.
class DevicesFilterWidget extends ConsumerStatefulWidget {
  final List<String>? preselectedNodeId;
  final bool onlineOnly;
  final bool scrollable;

  const DevicesFilterWidget({
    super.key,
    this.preselectedNodeId,
    this.onlineOnly = false,
    this.scrollable = true,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _DevicesFilterWidgetState();
}

class _DevicesFilterWidgetState extends ConsumerState<DevicesFilterWidget> {
  late DeviceFilterConfigNotifier notifier;

  @override
  void initState() {
    super.initState();

    notifier = ref.read(deviceFilterConfigProvider.notifier);
  }

  @override
  Widget build(BuildContext context) {
    final nodes = ref.watch(deviceManagerProvider).nodeDevices;
    // Each node's ID, location and MAC; the MAC keys the node's chip.
    List<(String, String, String)> connectedList = nodes
        .map((e) => (e.deviceID, e.getDeviceLocation(), e.getMacAddress()))
        .toList();
    final deviceUUID = widget.preselectedNodeId?.length == 1
        ? widget.preselectedNodeId?.first
        : null;
    final target =
        nodes.firstWhereOrNull((device) => device.deviceID == deviceUUID);
    final additionalRadios = (target == null
            ? ref.watch(deviceManagerProvider).externalDevices
            : target.connectedDevices)
        .fold(<String>{}, (radios, device) {
      final radio =
          ref.read(deviceManagerProvider.notifier).getBandConnectedBy(device);
      if (radio.isNotEmpty) {
        radios.add(radio);
      }
      return radios;
    });
    final wifiState = ref.watch(wifiListProvider);
    final wifiNames = [
      ...wifiState.mainWiFi.map((e) => e.ssid).toList().unique(),
      wifiState.guestWiFi.ssid,
    ];
    final radios = (ref
            .watch(dashboardManagerProvider.select((value) => value.mainRadios))
            .unique((x) => x.band)
            .map((e) => e.band)
            .toList()
          ..addAll(additionalRadios)
          ..add('Ethernet'))
        .unique((x) => x);
    final filterConfig = ref.watch(deviceFilterConfigProvider);
    final selectedNodeId = filterConfig.nodeFilter;
    final selectedWifi = filterConfig.wifiFilter;
    final selectedBand = filterConfig.bandFilter;
    final selectConnection = filterConfig.connectionFilter;
    final showOrphan = filterConfig.showOrphanNodes;

    if (showOrphan) {
      connectedList.add(('', 'unknown', ''));
    }
    return widget.scrollable
        ? SingleChildScrollView(
            physics: ScrollPhysics(),
            child: _FiltersWidget(
              widget: widget,
              selectConnection: selectConnection,
              notifier: notifier,
              connectedList: connectedList,
              selectedNodeId: selectedNodeId,
              wifiNames: wifiNames,
              selectedWifi: selectedWifi,
              radios: radios,
              selectedBand: selectedBand,
            ),
          )
        : Expanded(
            child: _FiltersWidget(
              widget: widget,
              selectConnection: selectConnection,
              notifier: notifier,
              connectedList: connectedList,
              selectedNodeId: selectedNodeId,
              wifiNames: wifiNames,
              selectedWifi: selectedWifi,
              radios: radios,
              selectedBand: selectedBand,
            ),
          );
  }
}

class _FiltersWidget extends StatelessWidget {
  const _FiltersWidget({
    required this.widget,
    required this.selectConnection,
    required this.notifier,
    required this.connectedList,
    required this.selectedNodeId,
    required this.wifiNames,
    required this.selectedWifi,
    required this.radios,
    required this.selectedBand,
  });

  final DevicesFilterWidget widget;
  final bool selectConnection;
  final DeviceFilterConfigNotifier notifier;
  final List<(String, String, String)> connectedList;
  final List<String> selectedNodeId;
  final List<String> wifiNames;
  final List<String> selectedWifi;
  final List<String> radios;
  final List<String> selectedBand;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.bottomLeft,
      child: Padding(
        padding: const EdgeInsets.all(Spacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppGap.small2(),
            AppText.titleSmall(loc(context).filters),
            const AppGap.medium(),
            FilteredChipsWidget<(String, bool)>(
                identifier: 'device-filter-status',
                chipKey: (data) => connectionFilterIdentifierKey(data.$2),
                title: loc(context).connectionStatus,
                dataList: [
                  (loc(context).online, true),
                  if (!widget.onlineOnly) (loc(context).offline, false)
                ],
                chipName: (data) => data?.$1 ?? '',
                checkIsSelected: (data) => selectConnection == (data?.$2),
                onSelected: (data, value) {
                  if (data == null) {
                    return;
                  }
                  if (value) {
                    notifier.updateConnectionFilter(data.$2);
                  }
                }),
            FilteredChipsWidget<(String, String, String)>(
                identifier: 'device-filter-node',
                chipKey: (data) => nodeFilterIdentifierKey(data.$1, data.$3),
                title: loc(context).connectedVia,
                dataList: connectedList,
                chipName: (data) => data?.$2 == 'unknown'
                    ? loc(context).unknown
                    : data?.$2 ?? '',
                checkIsSelected: (data) => selectConnection
                    ? selectedNodeId.contains(data?.$1)
                    : false,
                onSelected: selectConnection
                    ? (data, value) {
                        final deviceId = data?.$1;
                        if (deviceId == null) {
                          return;
                        }
                        if (value) {
                          notifier.updateNodeFilter(
                              List.from(selectedNodeId..add(deviceId)));
                        } else {
                          notifier.updateNodeFilter(
                              List.from(selectedNodeId..remove(deviceId)));
                        }
                      }
                    : null),
            FilteredChipsWidget<String>(
                identifier: 'device-filter-wifi',
                chipKey: wifiFilterIdentifierKey,
                title: loc(context).byWifi,
                dataList: wifiNames,
                chipName: (data) => data ?? '',
                checkIsSelected: (data) =>
                    selectConnection ? selectedWifi.contains(data) : false,
                onSelected: selectConnection
                    ? (data, value) {
                        if (data == null) {
                          return;
                        }
                        if (value) {
                          notifier.updateWifiFilter(
                              List.from(selectedWifi..add(data)));
                        } else {
                          notifier.updateWifiFilter(
                              List.from(selectedWifi..remove(data)));
                        }
                      }
                    : null),
            FilteredChipsWidget<String>(
                identifier: 'device-filter-band',
                chipKey: identifierSlug,
                title: loc(context).byConnection.capitalizeWords(),
                dataList: radios,
                chipName: (data) =>
                    data == 'Ethernet' ? loc(context).ethernet : (data ?? ''),
                checkIsSelected: (data) =>
                    selectConnection ? selectedBand.contains(data) : false,
                onSelected: selectConnection
                    ? (data, value) {
                        final band = data;
                        if (band == null) {
                          return;
                        }
                        if (value) {
                          notifier.updateBandFilter(
                              List.from(selectedBand..add(band)));
                        } else {
                          notifier.updateBandFilter(
                              List.from(selectedBand..remove(band)));
                        }
                      }
                    : null),
            const AppGap.medium(),
            AppTextButton.noPadding(
              loc(context).resetFilters,
              identifier: 'device-filter-reset',
              icon: LinksysIcons.restartAlt,
              onTap: () {
                notifier.initFilter(
                    preselectedNodeId: widget.preselectedNodeId);
              },
            )
          ],
        ),
      ),
    );
  }
}

class FilteredChipsWidget<T> extends ConsumerStatefulWidget {
  /// The identifier of the group: each chip is `{identifier}-{chipKey}`.
  final String identifier;

  /// The key of a chip's identifier, from its data (constitution 11.3).
  final String Function(T data) chipKey;
  final String title;
  final List<T> dataList;
  final String Function(T? data) chipName;
  final bool Function(T? data) checkIsSelected;
  final void Function(T? data, bool isSelected)? onSelected;

  const FilteredChipsWidget({
    super.key,
    required this.identifier,
    required this.chipKey,
    required this.title,
    required this.dataList,
    required this.chipName,
    required this.checkIsSelected,
    this.onSelected,
  });

  @override
  ConsumerState<FilteredChipsWidget<T>> createState() =>
      _FilteredChipsWidgetState();
}

class _FilteredChipsWidgetState<T>
    extends ConsumerState<FilteredChipsWidget<T>> {
  @override
  Widget build(BuildContext context) {
    return AppSection.withLabel(
        title: widget.title,
        content: Wrap(
          alignment: WrapAlignment.start,
          spacing: 8,
          runSpacing: 8,
          children: [
            // FilterChip takes no identifier, so a node of its own carries it
            // (constitution 11.1.2).
            ...widget.dataList.map((e) => Semantics(
                  container: true,
                  identifier: '${widget.identifier}-${widget.chipKey(e)}',
                  child: MergeSemantics(
                    child: Semantics(
                      label: widget.checkIsSelected(e) ? 'enabled' : 'disabled',
                      child: FilterChip(
                        label: AppText.bodySmall(
                          widget.chipName(e),
                          overflow: TextOverflow.ellipsis,
                        ),
                        onSelected: widget.onSelected != null
                            ? (value) {
                                widget.onSelected?.call(e, value);
                              }
                            : null,
                        selected: widget.checkIsSelected(e),
                      ),
                    ),
                  ),
                ))
          ],
        ));
  }
}
