import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/mixin/page_snackbar_mixin.dart';
import 'package:privacy_gui/util/wifi_credential.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/card/card.dart';
import 'package:privacygui_widgets/widgets/card/setting_card.dart';
import 'package:privacygui_widgets/widgets/container/responsive_layout.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';

import 'package:qr_flutter/qr_flutter.dart';

enum ShareWifiOption {
  clipboard(displayTitle: 'Copy to clipboard', iconId: 'copyDefault'),
  qrCode(displayTitle: 'Send QR code', iconId: 'qrcodeDefault'),
  textMessage(displayTitle: 'Text message', iconId: 'smsDefault'),
  email(displayTitle: 'Email', iconId: 'mailB'),
  more(displayTitle: 'More options', iconId: 'optionsDefault');

  const ShareWifiOption({required this.displayTitle, required this.iconId});

  final String displayTitle;
  final String iconId;
}

/// What the dashboard's Share WiFi dialog shows. Its identifier is its own and
/// fixed, `wifi-share-copy-password`, whichever page shows it.
class WiFiShareDetailView extends ConsumerStatefulWidget {
  final String ssid;
  final String password;

  /// What the QR code encodes. Without one the code is a WPA code for [ssid]
  /// and [password].
  final WiFiCredential? credential;

  const WiFiShareDetailView({
    Key? key,
    required this.ssid,
    required this.password,
    this.credential,
  }) : super(key: key);

  @override
  ConsumerState<WiFiShareDetailView> createState() =>
      _WiFiShareDetailViewState();
}

class _WiFiShareDetailViewState extends ConsumerState<WiFiShareDetailView>
    with PageSnackbarMixin {
  GlobalKey globalKey = GlobalKey();
  String get sharingContent =>
      'Connect to my WiFi Network:\n${widget.ssid}\n\nPassword: ${widget.password}';

  @override
  initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _wifiInfoSection(),
        const AppGap.medium(),
        AppCard(child: _qrcodeSection()),
      ],
    );
  }

  Widget _qrcodeSection() {
    return SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Align(
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Spacing.medium),
              child: AppText.labelLarge(loc(context).wifiShareQRScan),
            ),
          ),
          const Divider(),
          const AppGap.large2(),
          RepaintBoundary(
            key: globalKey,
            child: Container(
              color: Colors.white,
              height: ResponsiveLayout.isMobileLayout(context) ? 240 : 200,
              width: ResponsiveLayout.isMobileLayout(context) ? 240 : 200,
              child: QrImageView(
                data: (widget.credential ??
                        WiFiCredential(
                          ssid: widget.ssid,
                          password: widget.password,
                          type: SecurityType.wpa,
                        ))
                    .generate(),
              ),
            ),
          ),
          const AppGap.large2(),
        ],
      ),
    );
  }

  Widget _wifiInfoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSettingCard(
          title: loc(context).wifiName,
          description: widget.ssid,
        ),
        const AppGap.small3(),
        AppSettingCard(
          title: loc(context).wifiPassword,
          description: widget.password,
          trailing: AppIconButton(
            icon: LinksysIcons.fileCopy,
            identifier: 'wifi-share-copy-password',
            semanticLabel: 'file copy',
            onTap: () {
              Clipboard.setData(ClipboardData(text: widget.password))
                  .then((value) => showSharedCopiedSnackBar());
            },
          ),
        ),
        // AppText.labelLarge('${widget.numOfDevices} devices connected'),
      ],
    );
  }
}
