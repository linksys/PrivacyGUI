import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/page/components/widgets/write_guard.dart';
import 'package:privacy_gui/core/jnap/providers/polling_provider.dart';
import 'package:privacy_gui/core/jnap/providers/side_effect_provider.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_band.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_state.dart';
import 'package:privacy_gui/page/wifi_settings/_wifi_settings.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/util/qr_code.dart';
import 'package:privacy_gui/page/dashboard/views/components/loading_tile.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/card/card.dart';
import 'package:privacygui_widgets/widgets/container/responsive_layout.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';
import 'package:privacy_gui/util/export_selector/export_base.dart'
    if (dart.library.io) 'package:privacy_gui/util/export_selector/export_mobile.dart'
    if (dart.library.html) 'package:privacy_gui/util/export_selector/export_web.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:super_tooltip/super_tooltip.dart';

/// The key of [item]'s card in its identifiers (constitution 11.3): `guest`
/// for the guest network, of which a router has one; for a main network, the
/// band of each of its radios through [WiFiQRBand.identifierKey], joined by
/// hyphens, `2-4ghz` for `RADIO_2.4GHz` and `5ghz-5ghz-2` for `RADIO_5GHz`
/// and `RADIO_5GHz_2`. No two main networks share a radio.
String dashboardWiFiIdentifierKey(DashboardWiFiItem item) => item.isGuest
    ? 'guest'
    : item.radios
        .map((radio) => WiFiQRBand(
              label: radio.replaceAll('RADIO_', ''),
              credential: item.qrCredential,
            ).identifierKey)
        .join('-');

class DashboardWiFiGrid extends ConsumerStatefulWidget {
  const DashboardWiFiGrid({super.key});

  @override
  ConsumerState<DashboardWiFiGrid> createState() => _DashboardWiFiGridState();
}

class _DashboardWiFiGridState extends ConsumerState<DashboardWiFiGrid> {
  Map<String, SuperTooltipController> toolTipControllers = {};

  @override
  void dispose() {
    toolTipControllers.forEach((key, value) {
      value.dispose();
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items =
        ref.watch(dashboardHomeProvider.select((value) => value.wifis));
    final isLoading =
        (ref.watch(pollingProvider).value?.isReady ?? false) == false;
    final crossAxisCount = ResponsiveLayout.isMobileLayout(context) ? 1 : 2;
    final mainSpacing = ResponsiveLayout.columnPadding(context);
    const itemHeight = 176.0;
    final mainAxisCount = (items.length / crossAxisCount);

    final enabledWiFiCount =
        items.where((e) => !e.isGuest && e.isEnabled).length;
    final hasLanPort =
        ref.read(dashboardHomeProvider).lanPortConnections.isNotEmpty;
    final canBeDisabled = enabledWiFiCount > 1 || hasLanPort;

    return SizedBox(
      height: isLoading
          ? itemHeight * 2 + mainSpacing * 1
          : mainAxisCount * itemHeight +
              ((mainAxisCount == 0 ? 1 : mainAxisCount) - 1) * mainSpacing +
              100,
      child: isLoading
          ? AppCard(padding: EdgeInsets.zero, child: LoadingTile())
          : GridView.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: Spacing.medium,
                crossAxisSpacing: mainSpacing,
                // childAspectRatio: (3 / 2),
                mainAxisExtent: itemHeight,
              ),
              physics: const NeverScrollableScrollPhysics(),
              shrinkWrap: true,
              itemCount: isLoading ? 4 : items.length,
              itemBuilder: (context, index) {
                createWiFiCard() {
                  final item = items[index];
                  final controllerKey =
                      '${item.ssid}${item.radios.join()}${item.isGuest}';

                  SuperTooltipController? controller;
                  controller = toolTipControllers[controllerKey] ??
                      SuperTooltipController();
                  toolTipControllers[controllerKey] = controller;
                  return WiFiCard(
                    toolTipController: controller,
                    item: item,
                    index: index,
                    canBeDisabled: canBeDisabled,
                    beforeShowWiFiTip: () async {
                      for (var ctrl in toolTipControllers.values) {
                        if (ctrl.isVisible) {
                          await ctrl.hideTooltip();
                        }
                      }
                    },
                  );
                }

                return SizedBox(
                    height: itemHeight,
                    child: isLoading
                        ? AppCard(child: LoadingTile())
                        : createWiFiCard());
              },
            ),
    );
  }
}

class WiFiCard extends ConsumerStatefulWidget {
  final DashboardWiFiItem item;
  final int index;
  final bool canBeDisabled;
  final Future<void> Function()? beforeShowWiFiTip;
  final SuperTooltipController? toolTipController;

  const WiFiCard({
    Key? key,
    required this.item,
    required this.index,
    required this.canBeDisabled,
    this.beforeShowWiFiTip,
    this.toolTipController,
  }) : super(key: key);

  @override
  ConsumerState<WiFiCard> createState() => _WiFiCardState();
}

class _WiFiCardState extends ConsumerState<WiFiCard> {
  SuperTooltipController? _toolTipController;
  final qrBtnKey = GlobalKey();
  Completer? _completer;

  @override
  void initState() {
    super.initState();
    _toolTipController = widget.toolTipController;
  }

  @override
  void dispose() {
    // _toolTipController?.dispose();
    super.dispose();
  }

  /// The card's identifier, `dashboard-wifi-{key}`; its switch and share
  /// button are parts of it.
  String get _identifier =>
      'dashboard-wifi-${dashboardWiFiIdentifierKey(widget.item)}';

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraint) {
      return AppCard(
        identifier: _identifier,
        padding: const EdgeInsets.symmetric(
            vertical: Spacing.large2, horizontal: Spacing.large2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AppText.bodyMedium(
                  widget.item.isGuest
                      ? loc(context).guestWifi
                      : loc(context).wifiBand(widget.item.radios
                          .map((e) => e.replaceAll('RADIO_', ''))
                          .join('/')),
                ),
                WriteGuard(
                  child: AppSwitch(
                    identifier: '$_identifier-enable',
                    semanticLabel: widget.item.isGuest
                        ? 'guest'
                        : widget.item.radios
                            .map((e) => e.replaceAll('RADIO_', ''))
                            .join('/'),
                    value: widget.item.isEnabled,
                    onChanged: widget.item.isGuest ||
                            !widget.item.isEnabled ||
                            widget.canBeDisabled
                        ? (value) => _handleWifiToggled(value)
                        : null,
                  ),
                ),
              ],
            ),
            const AppGap.small2(),
            FittedBox(
              child: AppText.titleMedium(
                widget.item.ssid,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const AppGap.small2(),
            Row(
              children: [
                const Icon(LinksysIcons.devices),
                const AppGap.small2(),
                // Expanded, so a long count wraps within its two lines
                // before it reaches the QR code. In a Stack it had no width
                // limit and ran past the card in Japanese (#1802).
                Expanded(
                  child: AppText.labelLarge(
                    loc(context).nDevices(widget.item.numOfConnectedDevices),
                    maxLines: 2,
                  ),
                ),
                _buildTooltip(context),
              ],
            )
          ],
        ),
        onTap: () {
          context.pushNamed(RouteNamed.menuIncredibleWiFi,
              extra: {'wifiIndex': widget.index, 'guest': widget.item.isGuest});
        },
      );
    });
  }

  Widget _buildTooltip(BuildContext context) {
    return SuperTooltip(
      arrowTipDistance: 0,
      popupDirection: TooltipDirection.left,
      overlayDimensions: EdgeInsets.zero,
      bubbleDimensions: EdgeInsets.zero,
      showBarrier: false,
      controller: _toolTipController,
      showOnTap: false,
      content: Container(
        color: Colors.white,
        height: 200,
        width: 200,
        child: QrImageView(data: widget.item.qrCredential.generate()),
      ),
      child: MouseRegion(
        onHover: (e) async {
          if (!widget.item.isEnabled) {
            return;
          }

          await _completer?.future;
          final widgetPosition = _getWidgetPosition();
          final rect = Rect.fromCenter(
              center: widgetPosition + const Offset(20, 20),
              width: 40,
              height: 40);

          if (_toolTipController?.isVisible == false &&
              rect.contains(e.position)) {
            _completer = Completer();
            await widget.beforeShowWiFiTip?.call();
            await _toolTipController?.showTooltip();
            _completer?.complete();
          }
        },
        onExit: (e) async {
          await _completer?.future;
          if (_toolTipController?.isVisible == true) {
            await _toolTipController?.hideTooltip();
          }
        },
        child: SizedBox(
          width: 80,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              GestureDetector(
                child: AppIconButton(
                  key: qrBtnKey,
                  identifier: '$_identifier-share',
                  icon: LinksysIcons.qrCode,
                  semanticLabel: 'share',
                  onTap: () {
                    _showWiFiShareModal(context);
                  },
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleWifiToggled(bool value) async {
    final result = await showSwitchWifiDialog();
    if (result) {
      showSpinnerDialog(context);
      final wifiProvider = ref.read(wifiListProvider.notifier);
      await wifiProvider.fetch();
      if (widget.item.isGuest) {
        wifiProvider.setWiFiEnabled(value);
        await wifiProvider.save().then((value) => context.pop()).catchError(
            (error, stackTrace) {
          // Show RouterNotFound alert for the JNAP side effect error
          showRouterNotFoundAlert(context, ref,
              onComplete: () => context.pop());
        }, test: (error) => error is JNAPSideEffectError).onError(
            (error, statckTrace) {
          // Just dismiss the spinner for other unexpected errors
          context.pop();
        });
      } else {
        await wifiProvider
            .saveToggleEnabled(radios: widget.item.radios, enabled: value)
            .then((value) => context.pop())
            .catchError((error, stackTrace) {
          // Show RouterNotFound alert for the JNAP side effect error
          showRouterNotFoundAlert(context, ref,
              onComplete: () => context.pop());
        }, test: (error) => error is JNAPSideEffectError).onError(
                (error, statckTrace) {
          // Just dismiss the spinner for other unexpected errors
          context.pop();
        });
      }
    }
  }

  /// Whether the user confirmed the toggle. Cancelling or dismissing the dialog
  /// both close it with no answer, which is a no (#1668).
  Future<bool> showSwitchWifiDialog() async {
    final confirmed = await showSimpleAppDialog<bool>(
      context,
      title: loc(context).wifiListSaveModalTitle,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppText.bodyMedium(loc(context).wifiListSaveModalDesc),
            if (!widget.item.isGuest && widget.item.isEnabled)
              ..._disableGuestBandWarning(),
            const AppGap.medium(),
            AppText.bodyMedium(loc(context).doYouWantToContinue),
          ],
        ),
      ),
      actions: [
        AppTextButton(
          loc(context).cancel,
          identifier: 'dashboard-wifi-toggle-cancel',
          onTap: () => context.pop(false),
        ),
        AppTextButton(
          loc(context).ok,
          identifier: 'dashboard-wifi-toggle-ok',
          onTap: () => context.pop(true),
        ),
      ],
    );
    return confirmed ?? false;
  }

  List<Widget> _disableGuestBandWarning() {
    final guestWifiItem =
        ref.read(dashboardHomeProvider).wifis.firstWhere((e) => e.isGuest);
    // There will be only one radio item for each wifi card
    final currentRadio = widget.item.radios.first;
    return guestWifiItem.isEnabled
        ? [
            AppGap.small2(),
            AppText.labelMedium(
              loc(context).disableBandWarning(
                  WifiRadioBand.getByValue(currentRadio).bandName),
              color: Theme.of(context).colorScheme.error,
            )
          ]
        : [];
  }

  void _showWiFiShareModal(BuildContext context) {
    showSimpleAppDialog(context,
        title: loc(context).shareWiFi,
        content: SingleChildScrollView(
          child: WiFiShareDetailView(
            ssid: widget.item.ssid,
            password: widget.item.password,
            credential: widget.item.qrCredential,
          ),
        ),
        actions: [
          AppTextButton(loc(context).close,
              identifier: 'dashboard-wifi-share-close', onTap: () {
            context.pop();
          }, color: Theme.of(context).colorScheme.onSurface),
          AppTextButton(loc(context).downloadQR,
              identifier: 'dashboard-wifi-share-download', onTap: () async {
            createWiFiQRCode(widget.item.qrCredential).then((imageBytes) {
              exportFileFromBytes(
                  fileName: 'share_wifi_${widget.item.ssid}.png',
                  utf8Bytes: imageBytes);
            });
          }),
        ]);
  }

  Offset _getWidgetPosition() {
    final RenderBox renderBox =
        qrBtnKey.currentContext?.findRenderObject() as RenderBox;
    return renderBox.localToGlobal(Offset.zero);
  }
}
