import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/page/instant_device/views/device_list_widget.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_item.dart';
import 'package:privacy_gui/page/wifi_settings/views/widgets/validators.dart';
import 'package:privacy_gui/page/wifi_settings/views/widgets/wifi_name_field.dart';
import 'package:privacy_gui/page/wifi_settings/views/widgets/wifi_password_field.dart';
import 'package:privacy_gui/page/wifi_settings/views/wifi_term_titles.dart';
import 'package:privacygui_widgets/widgets/buttons/button.dart';
import 'package:privacygui_widgets/widgets/radios/radio_list.dart';
import 'package:privacygui_widgets/widgets/text/app_text.dart';

/// The modals that edit a band's settings. One is open at a time, so their
/// identifiers are fixed (constitution 11.3): a list and its `-cancel` and
/// `-ok` buttons, `wifi-security-mode`, `wifi-mode`, `wifi-channel` and
/// `wifi-channel-width`, with each item keyed by the value the router sends,
/// through [identifierSlug], or by its number for a channel. The name and
/// password modals' buttons are `dialog-positive` and `dialog-negative`.
mixin WifiSettingModalMixin<T extends StatefulWidget> on State<T> {
  void showWiFiNameModal(
      String initValue, void Function(String) onEdited) async {
    final wifiSSIDValidator = getWifiSSIDValidator();
    TextEditingController controller = TextEditingController()
      ..text = initValue;
    final result = await showSubmitAppDialog<String>(
      context,
      title: loc(context).wifiName,
      contentBuilder: (context, setState, onSubmit) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          WifiNameField(
            controller: controller,
            onChanged: (value) {
              setState(() {
                // Do setState to show error message
              });
            },
            onSubmitted: (_) {
              if (wifiSSIDValidator.validate(controller.text)) {
                context.pop(controller.text);
              }
            },
          ),
        ],
      ),
      event: () async => controller.text,
      checkPositiveEnabled: () => wifiSSIDValidator.validate(controller.text),
    );

    if (result != null) {
      onEdited.call(result);
    }
  }

  void showWifiPasswordModal(
      String initValue, void Function(String) onEdited) async {
    final wifiPasswordValidator = getWifiPasswordValidator();
    TextEditingController controller = TextEditingController()
      ..text = initValue;
    bool isPasswordValid = true;
    bool isLength64 = initValue.length == 64;
    final result = await showSubmitAppDialog<String>(
      context,
      title: loc(context).wifiPassword,
      contentBuilder: (context, setState, onSubmit) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            WifiPasswordField(
              controller: controller,
              isLength64: isLength64,
              onChanged: (value) {
                setState(() {
                  isLength64 = value.length == 64;
                });
              },
              onValidationChanged: (isValid) => setState(() {
                isPasswordValid =
                    wifiPasswordValidator.validate(controller.text);
              }),
              onSubmitted: (_) {
                if (wifiPasswordValidator.validate(controller.text)) {
                  context.pop(controller.text);
                }
              },
            ),
          ],
        ),
      ),
      event: () async => controller.text,
      checkPositiveEnabled: () => isPasswordValid,
    );

    if (result != null) {
      onEdited(result);
    }
  }

  void showSecurityModeModal(
    WifiSecurityType type,
    List<WifiSecurityType> list,
    void Function(WifiSecurityType) onSelected,
  ) async {
    WifiSecurityType selected = type;
    final result = await showSimpleAppDialog<WifiSecurityType?>(context,
        title: loc(context).securityMode,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppRadioList<WifiSecurityType>(
              identifier: 'wifi-security-mode',
              itemKey: (type) => identifierSlug(type.value),
              initial: type,
              mainAxisSize: MainAxisSize.min,
              items: list
                  .map((e) => AppRadioListItem(
                        title: getWifiSecurityTypeTitle(context, e),
                        value: e,
                      ))
                  .toList(),
              onChanged: (index, selectedType) {
                if (selectedType != null) {
                  selected = selectedType;
                }
              },
            ),
          ],
        ),
        actions: [
          AppTextButton(
            loc(context).cancel,
            identifier: 'wifi-security-mode-cancel',
            onTap: () {
              context.pop();
            },
          ),
          AppTextButton(
            loc(context).ok,
            identifier: 'wifi-security-mode-ok',
            onTap: () {
              context.pop(selected);
            },
          ),
        ]);

    if (result != null) {
      onSelected.call(result);
    }
  }

  void showWirelessWiFiModeModal(
    WifiWirelessMode mode,
    WifiWirelessMode? defaultMixedMode,
    List<WifiWirelessMode> list,
    List<WifiWirelessMode> availablelist,
    void Function(WifiWirelessMode) onSelected,
  ) async {
    WifiWirelessMode selected = mode;
    final result = await showSimpleAppDialog<WifiWirelessMode?>(context,
        title: loc(context).wifiMode,
        // Taller than a short window (#1802).
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppRadioList<WifiWirelessMode>(
              identifier: 'wifi-mode',
              itemKey: (mode) => identifierSlug(mode.value),
              initial: mode,
              mainAxisSize: MainAxisSize.min,
              items: list
                  .map((e) => AppRadioListItem(
                        title: getWifiWirelessModeTitle(
                            context, e, defaultMixedMode),
                        value: e,
                        subTitleWidget: !availablelist.contains(e)
                            ? AppText.bodySmall(
                                loc(context).wifiModeNotAvailable,
                                color: Theme.of(context).colorScheme.error,
                              )
                            : null,
                      ))
                  .toList(),
              onChanged: (index, selectedType) {
                if (selectedType != null) {
                  selected = selectedType;
                }
              },
            ),
          ],
        ),
        actions: [
          AppTextButton(
            loc(context).cancel,
            identifier: 'wifi-mode-cancel',
            onTap: () {
              context.pop();
            },
          ),
          AppTextButton(
            loc(context).ok,
            identifier: 'wifi-mode-ok',
            onTap: () {
              context.pop(selected);
            },
          ),
        ]);

    if (result != null) {
      onSelected.call(result);
    }
  }

  void showChannelModal(
    int channel,
    List<int> list,
    WifiRadioBand band,
    void Function(int) onSelected,
  ) async {
    int selected = channel;
    final result = await showSimpleAppDialog<int?>(context,
        title: loc(context).channel,
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppRadioList<int>(
                identifier: 'wifi-channel',
                itemKey: (channel) => '$channel',
                initial: channel,
                mainAxisSize: MainAxisSize.min,
                items: list
                    .map((e) => AppRadioListItem(
                          title: getWifiChannelTitle(context, e, band),
                          value: e,
                        ))
                    .toList(),
                onChanged: (index, selectedType) {
                  if (selectedType != null) {
                    selected = selectedType;
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          AppTextButton(
            loc(context).cancel,
            identifier: 'wifi-channel-cancel',
            onTap: () {
              context.pop();
            },
          ),
          AppTextButton(
            loc(context).ok,
            identifier: 'wifi-channel-ok',
            onTap: () {
              context.pop(selected);
            },
          ),
        ]);

    if (result != null) {
      onSelected.call(result);
    }
  }

  void showChannelWidthModal(
    WifiChannelWidth channelWidth,
    List<WifiChannelWidth> list,
    List<WifiChannelWidth> validList,
    void Function(WifiChannelWidth) onSelected,
  ) async {
    WifiChannelWidth selected = channelWidth;
    final result = await showSimpleAppDialog<WifiChannelWidth?>(context,
        title: loc(context).channelWidth,
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppRadioList<WifiChannelWidth>(
                identifier: 'wifi-channel-width',
                itemKey: (width) => identifierSlug(width.value),
                initial: channelWidth,
                mainAxisSize: MainAxisSize.min,
                items: list
                    .map((e) => AppRadioListItem(
                          title: getWifiChannelWidthTitle(
                            context,
                            e,
                          ),
                          value: e,
                          enabled: validList.contains(e),
                        ))
                    .toList(),
                onChanged: (index, selectedType) {
                  if (selectedType != null) {
                    selected = selectedType;
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          AppTextButton(
            loc(context).cancel,
            identifier: 'wifi-channel-width-cancel',
            onTap: () {
              context.pop();
            },
          ),
          AppTextButton(
            loc(context).ok,
            identifier: 'wifi-channel-width-ok',
            onTap: () {
              context.pop(selected);
            },
          ),
        ]);

    if (result != null) {
      onSelected.call(result);
    }
  }
}
