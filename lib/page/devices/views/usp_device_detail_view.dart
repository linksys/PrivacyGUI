import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/route/navigation_extensions.dart';
import 'package:privacy_gui/components/ui_kit_page_view.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/utils/device_classifier.dart';
import 'package:privacy_gui/core/utils/ipv6_address.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart'
    hide ConnectionType;
import 'package:privacy_gui/page/_shared/components/usp_mutation_helper.dart';
import 'package:privacy_gui/page/_shared/components/detail_widgets.dart';
import 'package:privacy_gui/page/_shared/components/device_category_ui.dart';
import 'package:privacy_gui/page/_shared/components/layout_blocks.dart';
import 'package:privacy_gui/page/dhcp/providers/usp_dhcp_reservations_notifier.dart';
import 'package:privacy_gui/page/devices/providers/device_detail_provider.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/devices/views/components/device_data_used_tiles.dart';
import 'package:privacy_gui/page/devices/views/dialogs/device_identity_edit_dialog.dart';
import 'package:privacy_gui/page/devices/views/components/usp_signal_strength_indicator.dart';
import 'package:privacy_gui/page/shell/usp_top_bar.dart';
import 'package:privacy_gui/page/_shared/helpers/lan_host_ipv4_message.dart';
import 'package:privacy_gui/page/_shared/helpers/read_lan_for_host_check.dart';
import 'package:privacy_gui/util/network_utils.dart';
import 'package:privacy_gui/validator_rules/lan_host_ipv4.dart';
import 'package:privacy_gui/page/_shared/components/wifi_ui.dart';
import 'package:ui_kit_library/ui_kit.dart';

class UspDeviceDetailView extends ConsumerWidget {
  final String mac;

  const UspDeviceDetailView({super.key, required this.mac});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(uspDeviceDetailProvider(mac));

    return UiKitPageView.withSliver(
      identifier: 'device-detail',
      scrollable: true,
      title: loc(context).deviceDetail,
      topbar: const PreferredSize(
        preferredSize: Size.fromHeight(64),
        child: UspTopBar(),
      ),
      backFallback: RouteNamed.uspDeviceList,
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: (childContext, constraints) {
        if (detail.device == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText.titleMedium(loc(context).deviceNotFound),
                AppGap.lg(),
                AppButton.text(
                  label: loc(context).backToDevices,
                  onTap: () =>
                      context.navigateBack(fallback: RouteNamed.uspDeviceList),
                ),
              ],
            ),
          );
        }
        return UspDeviceDetailBody(mac: mac);
      },
    );
  }
}

/// Everything the device detail page shows of a device: its cards, laid out by
/// the screen's width. Shared with Live's panel (#2152).
class UspDeviceDetailBody extends ConsumerStatefulWidget {
  const UspDeviceDetailBody(
      {super.key, required this.mac, this.narrow = false});

  final String mac;

  /// Laid out narrow whatever the screen's width: Live's panel is 368px wide
  /// on a desktop.
  final bool narrow;

  @override
  ConsumerState<UspDeviceDetailBody> createState() =>
      _UspDeviceDetailBodyState();
}

class _UspDeviceDetailBodyState extends ConsumerState<UspDeviceDetailBody> {
  bool _ipv6Expanded = false;

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(uspDeviceDetailProvider(widget.mac));
    final isLoading = ref.watch(uspMutationLoadingProvider) == 'dhcp';
    final device = detail.device;
    if (device == null) return const SizedBox.shrink();
    if (widget.narrow) {
      return _buildMobileLayout(context, ref, device, detail, isLoading);
    }
    return AppResponsiveLayout(
      mobile: (_) =>
          _buildMobileLayout(context, ref, device, detail, isLoading),
      tablet: (_) =>
          _buildMobileLayout(context, ref, device, detail, isLoading),
      desktop: (_) =>
          _buildDesktopLayout(context, ref, device, detail, isLoading),
    );
  }

  // ===========================================================================
  // Layouts
  // ===========================================================================

  Widget _buildMobileLayout(BuildContext context, WidgetRef ref,
      ClientDevice device, DeviceDetailState detail, bool isLoading) {
    return Column(
      children: [
        _buildDeviceIdentityCard(context, device),
        AppGap.lg(),
        _buildConnectionStatusCard(context, device),
        AppGap.lg(),
        if (device.shouldShowWifiDetails) ...[
          _buildWifiDetailsCard(context, device),
          AppGap.lg(),
        ],
        _buildDhcpCard(context, ref, device, detail, isLoading),
      ],
    );
  }

  Widget _buildDesktopLayout(BuildContext context, WidgetRef ref,
      ClientDevice device, DeviceDetailState detail, bool isLoading) {
    return Column(
      children: [
        DetailGridRow(
          left: _buildDeviceIdentityCard(context, device),
          right: _buildConnectionStatusCard(context, device),
        ),
        AppGap.gutter(),
        DetailGridRow(
          left: device.shouldShowWifiDetails
              ? _buildWifiDetailsCard(context, device)
              : _buildNetworkAddressesCard(context, device),
          right: _buildDhcpCard(context, ref, device, detail, isLoading),
        ),
      ],
    );
  }

  // ===========================================================================
  // Device Identity Card
  // ===========================================================================

  Widget _buildDeviceIdentityCard(BuildContext context, ClientDevice device) {
    final category = DeviceClassifier.classifyClient(device);
    final vendor = DeviceClassifier.manufacturerOf(device);
    final colorScheme = Theme.of(context).colorScheme;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Block
          LayoutBlock(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.sm),
                  ),
                  child: Icon(
                    category.icon,
                    size: 28,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                AppGap.md(),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DetailEditableName(
                        name: device.displayName,
                        editLabel: loc(context).editDevice,
                        identifier: 'device-detail-edit-identity',
                        onEdit: device.hostRowMacs.isEmpty
                            ? null
                            : () => _editIdentity(context, ref, device),
                      ),
                      AppGap.xxs(),
                      AppText.labelMedium(
                        category.resolveLabel(context),
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
                DetailStatusBadge(isActive: device.isActive),
              ],
            ),
          ),
          AppGap.sm(),
          // Device Info Block
          DetailInfoBlock(
            children: [
              if (vendor != null)
                DetailInfoTile(
                  icon: Icons.business,
                  label: loc(context).manufacturer,
                  value: vendor,
                ),
              DetailCopyableTile(
                icon: Icons.memory,
                label: loc(context).macAddress,
                value: device.mac,
              ),
              // Whenever the host name is non-empty, even when it is also the
              // display name: with no friendly name it is, and hiding the row
              // then hid the only name the device reported (#1686 item 3).
              if (device.hostName.isNotEmpty)
                DetailInfoTile(
                  icon: Icons.dns,
                  label: loc(context).hostname,
                  value: device.hostName,
                ),
              if (device.modelName?.isNotEmpty == true)
                DetailInfoTile(
                  icon: Icons.devices,
                  label: loc(context).model,
                  value: device.modelName!,
                ),
              if (device.operatingSystem?.isNotEmpty == true)
                DetailInfoTile(
                  icon: Icons.computer,
                  label: loc(context).operatingSystem,
                  value: device.operatingSystem!,
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // Connection Status Card
  // ===========================================================================

  Widget _buildConnectionStatusCard(BuildContext context, ClientDevice device) {
    final hasMultipleInterfaces = device.hasMultipleInterfaces;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailCardHeader(
            icon:
                hasMultipleInterfaces ? Icons.hub : device.connectionType.icon,
            title: hasMultipleInterfaces
                ? loc(context).networkConnections(device.interfaceCount)
                : (device.isWifi
                    ? loc(context).wifiConnection
                    : loc(context).wiredConnection),
          ),
          AppGap.md(),
          if (hasMultipleInterfaces) ...[
            _buildMultiInterfaceSection(context, device),
          ] else ...[
            DetailInfoBlock(
              children: [
                // No IPv4 (#1838): the slot reads the placeholder, and there is
                // nothing to copy. The same rule as the reservation card below.
                if (isUsableHostIpv4(device.ip))
                  DetailCopyableTile(
                    icon: Icons.language,
                    label: loc(context).ipAddress,
                    value: device.ip,
                  )
                else
                  DetailInfoTile(
                    icon: Icons.language,
                    label: loc(context).ipAddress,
                    value: NetworkUtils.noAddress,
                  ),
                if (device.ipv6Addresses.isNotEmpty)
                  _buildIpv6Section(context, device.ipv6Addresses),
                if (device.parentNodeName != null)
                  DetailInfoTile(
                    icon: Icons.router,
                    label: loc(context).connectedTo,
                    value: device.parentNodeName!,
                  ),
                if (device.hasDataUsed) DeviceDataUsedTiles(device: device),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ===========================================================================
  // Multi-Interface Section
  // ===========================================================================

  Widget _buildMultiInterfaceSection(
      BuildContext context, ClientDevice device) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Primary interface
        _buildInterfaceLayoutBlock(
          context,
          isPrimary: true,
          isActive: device.isActive,
          isWifi: device.isWifi,
          mac: device.mac,
          ip: device.ip,
          band: wifiBandLabel(context, device.wifi),
          mloUnknown: device.wifi?.mloUnknown ?? false,
          ssidName: device.ssidName,
          signalStrength: device.signalStrength,
        ),
        // Additional interfaces
        for (final iface in device.additionalInterfaces) ...[
          AppGap.sm(),
          _buildInterfaceLayoutBlock(
            context,
            isPrimary: false,
            isActive: iface.isActive,
            isWifi: iface.isWifi,
            mac: iface.mac,
            ip: iface.ip,
            band: wifiBandLabel(context, iface.wifi),
            mloUnknown: iface.wifi?.mloUnknown ?? false,
            ssidName: iface.ssidName,
            signalStrength: iface.signalStrength,
          ),
        ],
        // Parent node
        if (device.parentNodeName != null) ...[
          AppGap.sm(),
          LayoutBlock(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: DetailInfoTile(
              icon: Icons.router,
              label: loc(context).connectedTo,
              value: device.parentNodeName!,
            ),
          ),
        ],
        // One total for the device, over every interface above (#1927).
        if (device.hasDataUsed) ...[
          AppGap.sm(),
          LayoutBlock(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: DeviceDataUsedTiles(device: device),
          ),
        ],
      ],
    );
  }

  Widget _buildInterfaceLayoutBlock(
    BuildContext context, {
    required bool isPrimary,
    required bool isActive,
    required bool isWifi,
    required String mac,
    required String ip,
    String? band,
    bool mloUnknown = false,
    String? ssidName,
    int? signalStrength,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return LayoutBlock(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isWifi ? Icons.wifi : Icons.settings_ethernet,
                size: 18,
                color: isActive
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
              AppGap.sm(),
              AppText.labelMedium(
                isWifi ? loc(context).wifi : loc(context).ethernet,
                color: isActive
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant,
              ),
              if (isPrimary) ...[
                AppGap.sm(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(AppSpacing.xxs),
                  ),
                  child: AppText.labelSmall(
                    loc(context).primary,
                    color: colorScheme.onPrimary,
                  ),
                ),
              ],
              const Spacer(),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: isActive ? Colors.green : Colors.grey,
                  shape: BoxShape.circle,
                ),
              ),
              AppGap.xs(),
              AppText.labelSmall(
                isActive ? loc(context).online : loc(context).offline,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
          AppGap.sm(),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText.bodySmall(
                      loc(context)
                          .ipLabel(NetworkUtils.addressOrPlaceholder(ip)),
                      color: colorScheme.onSurfaceVariant,
                    ),
                    AppText.bodySmall(
                      loc(context).macLabel(mac),
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              if (isWifi && (band != null || ssidName != null || mloUnknown))
                // Flexible, not a bare Column: `MLO (2.4GHz + 5GHz)` and the
                // MLO hint are longer than a band, and an unbounded column
                // would take its width from the IP / MAC column beside it.
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (band != null)
                        AppText.bodySmall(
                          band,
                          color: colorScheme.onSurfaceVariant,
                          textAlign: TextAlign.end,
                        ),
                      if (ssidName != null)
                        AppText.bodySmall(
                          ssidName,
                          color: colorScheme.onSurfaceVariant,
                          textAlign: TextAlign.end,
                        ),
                      // Stacked under band and SSID rather than beside them
                      // (#1686): the row has no width to spare on a phone.
                      if (mloUnknown)
                        AppText.bodySmall(
                          loc(context).mloStatusUnavailable,
                          color: colorScheme.onSurfaceVariant,
                          textAlign: TextAlign.end,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // WiFi Details Card
  // ===========================================================================

  Widget _buildWifiDetailsCard(BuildContext context, ClientDevice device) {
    final hasSignalData = device.signalStrength != null;
    final hasSpeedData =
        device.downlinkRate != null || device.uplinkRate != null;
    final bandLabel = wifiBandLabel(context, device.wifi);
    final mloUnknown = device.wifi?.mloUnknown ?? false;
    final hasBandSsid =
        bandLabel != null || device.ssidName != null || mloUnknown;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailCardHeader(
            icon: Icons.signal_wifi_4_bar,
            title: loc(context).signalAndSpeed,
          ),
          AppGap.md(),
          if (!device.hasWifiData)
            LayoutBlock(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                  AppGap.sm(),
                  Expanded(
                    child: AppText.bodyMedium(
                      loc(context).signalDataNotAvailable,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          if (hasSignalData) ...[
            _buildSignalLayoutBlock(context, device),
            AppGap.sm(),
          ],
          if (hasSpeedData) ...[
            _buildSpeedRow(context, device),
            AppGap.sm(),
          ],
          if (hasBandSsid)
            Row(
              children: [
                if (bandLabel != null || mloUnknown) ...[
                  Expanded(
                    child: LayoutBlock(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.wifi_channel,
                                  size: 16,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                              AppGap.xs(),
                              AppText.labelSmall(loc(context).band,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                            ],
                          ),
                          AppGap.xs(),
                          if (bandLabel != null) AppText.bodyMedium(bandLabel),
                          // Stacked under the band (#1686): the card is half
                          // the row, with no width to put it beside.
                          if (mloUnknown)
                            AppText.bodySmall(
                              loc(context).mloStatusUnavailable,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (device.ssidName != null) AppGap.sm(),
                ],
                if (device.ssidName != null)
                  Expanded(
                    child: LayoutBlock(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.wifi,
                                  size: 16,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                              AppGap.xs(),
                              AppText.labelSmall(loc(context).network,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                            ],
                          ),
                          AppGap.xs(),
                          AppText.bodyMedium(device.ssidName!),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildSignalLayoutBlock(BuildContext context, ClientDevice device) {
    return LayoutBlock(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          UspSignalStrengthIndicator(
            rssi: device.signalStrength!,
            maxBarHeight: 24,
            barWidth: 6,
            barSpacing: 3,
            showLabel: false,
          ),
          AppGap.lg(),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText.titleMedium(loc(context)
                    .signalStrengthDbm(device.signalStrength.toString())),
                AppText.labelSmall(
                  getWifiSignalLevel(device.signalStrength)
                      .resolveLabel(context),
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The last rates the link used, one card per direction, stacked.
  ///
  /// `LastDataDownlinkRate` / `LastDataUplinkRate` are the rate most recently
  /// used to send data (TR-181), not throughput: an idle client often reads
  /// 6 Mbps. The captions say so (#1686 item 4), and they no longer fit side
  /// by side: at 320px each half-width caption had 81dp, and 107 of the 208
  /// locale × width captions ellipsized. Stacked, each gets the full width.
  Widget _buildSpeedRow(BuildContext context, ClientDevice device) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (device.downlinkRate != null)
          DetailSpeedCard(
            icon: Icons.arrow_downward,
            label: loc(context).lastDownloadRate,
            speedKbps: device.downlinkRate!,
            color: colorScheme.primary,
          ),
        if (device.downlinkRate != null && device.uplinkRate != null)
          AppGap.sm(),
        if (device.uplinkRate != null)
          DetailSpeedCard(
            icon: Icons.arrow_upward,
            label: loc(context).lastUploadRate,
            speedKbps: device.uplinkRate!,
            color: colorScheme.tertiary,
          ),
      ],
    );
  }

  // ===========================================================================
  // Network Addresses Card (for non-active or wired devices on desktop)
  // ===========================================================================

  Widget _buildNetworkAddressesCard(BuildContext context, ClientDevice device) {
    final isWifi = device.isWifi;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailCardHeader(
            icon: isWifi ? Icons.wifi_off : Icons.cable,
            title: loc(context).networkDetails,
          ),
          AppGap.md(),
          DetailInfoBlock(
            children: [
              DetailInfoTile(
                icon: isWifi ? Icons.wifi : Icons.settings_ethernet,
                label: loc(context).connectionType,
                value: isWifi
                    ? loc(context).wifiWireless
                    : loc(context).ethernetWired,
              ),
              if (device.parentNodeName != null)
                DetailInfoTile(
                  icon: Icons.router,
                  label: loc(context).connectedTo,
                  value: device.parentNodeName!,
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // DHCP Reservation Card
  // ===========================================================================

  Widget _buildDhcpCard(BuildContext context, WidgetRef ref,
      ClientDevice device, DeviceDetailState detail, bool isLoading) {
    final colorScheme = Theme.of(context).colorScheme;
    // The rule every reservation form uses (#1838): `0.0.0.0` reads as no
    // IPv4, so the no-IPv4 text shows and Reserve is disabled.
    final hasValidIpv4 = isUsableHostIpv4(device.ip);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailCardHeader(
            icon: Icons.bookmark,
            title: loc(context).dhcpReservation,
          ),
          AppGap.md(),
          if (detail.hasReservation) ...[
            LayoutBlock(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle,
                    color: colorScheme.primary,
                    size: 20,
                  ),
                  AppGap.sm(),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppText.labelMedium(loc(context).reserved),
                        AppText.bodyMedium(detail.reservation!.ip),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            AppGap.md(),
            AppButton.primaryOutline(
              label: loc(context).releaseReservation,
              identifier: 'device-reservation-release',
              isLoading: isLoading,
              onTap: isLoading
                  ? null
                  : () => _releaseReservation(context, ref, detail),
            ),
          ] else ...[
            LayoutBlock(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Icon(
                    hasValidIpv4 ? Icons.info_outline : Icons.warning_amber,
                    color: colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                  AppGap.sm(),
                  Expanded(
                    child: AppText.bodyMedium(
                      hasValidIpv4
                          ? loc(context).noReservationIpMayChange
                          : loc(context).noIpv4AddressDesc,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            AppGap.md(),
            AppButton.primary(
              label: loc(context).reserveIpAddress,
              identifier: 'device-reservation-reserve',
              isLoading: isLoading,
              onTap: isLoading || !hasValidIpv4
                  ? null
                  : () => _reserveIp(context, ref, device),
            ),
          ],
        ],
      ),
    );
  }

  // ===========================================================================
  // IPv6 Section
  // ===========================================================================

  Widget _buildIpv6Section(BuildContext context, List<String> rawAddresses) {
    final colorScheme = Theme.of(context).colorScheme;
    // Surface globally routable addresses first so the collapsed view (which
    // shows only the first entry) never leads with a link-local address, while
    // still enumerating every address when expanded. See #1128/#1129.
    final addresses = preferGlobalIpv6First(rawAddresses);
    final displayCount = _ipv6Expanded ? addresses.length : 1;
    // When the representative (first) address is link-local, the leading icon
    // itself signals the scope (public_off + tooltip) instead of a duplicate
    // trailing badge. See #1128/#1129.
    final leadingIsLinkLocal =
        addresses.isNotEmpty && isLinkLocalIpv6(addresses.first);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (leadingIsLinkLocal)
          const Ipv6ScopeBadge(size: 16)
        else
          Icon(Icons.language, size: 16, color: colorScheme.onSurfaceVariant),
        AppGap.sm(),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppText.labelSmall(
                    addresses.length > 1
                        ? loc(context).ipv6Addresses
                        : loc(context).ipv6Address,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  if (addresses.length > 1) ...[
                    const Spacer(),
                    InkWell(
                      onTap: () =>
                          setState(() => _ipv6Expanded = !_ipv6Expanded),
                      borderRadius: BorderRadius.circular(AppSpacing.xs),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                          vertical: AppSpacing.xxs,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppText.labelSmall(
                              _ipv6Expanded
                                  ? loc(context).showLess
                                  : loc(context).nMore(addresses.length - 1),
                              color: colorScheme.primary,
                            ),
                            Icon(
                              _ipv6Expanded
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              size: 16,
                              color: colorScheme.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              ...addresses.take(displayCount).map(
                    (addr) => Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xxs),
                      child: DetailCopyableText(text: addr),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // Identity Actions
  // ===========================================================================

  /// Names the client and picks its icon (#1691). The dialog saves and shows
  /// its own progress and errors; this page only confirms a finished save.
  Future<void> _editIdentity(
      BuildContext context, WidgetRef ref, ClientDevice device) async {
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (_) => DeviceIdentityEditDialog(
        initialName: device.userDeviceName ?? '',
        initialCategory:
            DeviceCategory.fromUserTypeCode(device.userDeviceType) ??
                DeviceCategory.unknown,
        hasUserType: device.userDeviceType != null,
        // What an empty name shows: cleared, FriendlyName falls back to
        // devidentd's detected name, else the host name. The detected name is
        // read on firmware with X_LINKSYS_DetectedName (FWDEV#224).
        detectedName: device.detectedName ?? device.hostName,
        onSave: (name, category) =>
            ref.read(devicesDataProvider.notifier).updateIdentity(
                  macs: device.hostRowMacs,
                  name: name,
                  userTypeCode: category?.userTypeCode,
                ),
      ),
    );
    if (saved == true && context.mounted) {
      showSuccessSnackBar(context, loc(context).changesSaved);
    }
  }

  // ===========================================================================
  // DHCP Actions
  // ===========================================================================

  /// Reserves the device's address, after the same LAN-host check the DHCP
  /// reservation dialog runs (#1838). An address that fails it is not sent;
  /// the snackbar says why.
  Future<void> _reserveIp(
      BuildContext context, WidgetRef ref, ClientDevice device) async {
    final lan = await readLanForHostCheck(context, ref);
    if (lan == null || !context.mounted) return;
    final problem =
        lanHostIpv4Problem(device.ip, lanIp: lan.ip, lanSubnetMask: lan.mask);
    if (problem != null) {
      showFailedSnackBar(context, lanHostIpv4Message(context, problem));
      return;
    }
    await performUspMutation(
      context,
      ref,
      loadingKey: 'dhcp',
      mutation: () => ref
          .read(uspDhcpReservationsProvider.notifier)
          .immediateAdd(mac: device.mac, ip: device.ip),
      successMessage: loc(context).ipAddressReserved,
    );
  }

  Future<void> _releaseReservation(
      BuildContext context, WidgetRef ref, DeviceDetailState detail) async {
    await performUspMutation(
      context,
      ref,
      loadingKey: 'dhcp',
      mutation: () => ref
          .read(uspDhcpReservationsProvider.notifier)
          .immediateDelete(detail.reservation!.instancePath!),
      successMessage: loc(context).reservationReleased,
    );
  }
}
