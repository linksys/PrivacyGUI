import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/model/pnp_step.dart';
import 'package:privacy_gui/page/instant_setup/widgets/wifi_password_widget.dart';
import 'package:privacy_gui/page/instant_setup/widgets/wifi_ssid_widget.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_band.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_warning_card.dart';
import 'package:privacy_gui/util/wifi_credential.dart';
import 'package:privacy_gui/validator_rules/input_validators.dart';
import 'package:privacy_gui/validator_rules/rules.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/card/card.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';

/// The key of a radio's fields in their identifiers (constitution 11.3): the
/// key WiFi Settings gives the radio's QR card, [WiFiQRBand.identifierKey] of
/// its ID without `RADIO_`, so `RADIO_2.4GHz` gives `2-4ghz` and
/// `RADIO_5GHz_2` gives `5ghz-2`. The ID, not the band: a tri-band router's
/// two 5 GHz radios both report the band `5GHz`.
String pnpWiFiRadioIdentifierKey(String radioId) => WiFiQRBand(
      label: radioId.replaceFirst('RADIO_', ''),
      // The key comes from the label alone.
      credential: const WiFiCredential(),
    ).identifierKey;

class PersonalWiFiStep extends PnpStep {
  static int id = 0;

  // Unified mode controllers
  TextEditingController? _ssidEditController;
  TextEditingController? _passwordEditController;

  // Split mode controllers
  Map<String, TextEditingController>? _perBandSsidControllers;
  Map<String, TextEditingController>? _perBandPasswordControllers;

  // WiFi settings
  PnpWiFiSettings? _wifiSettings;

  // Fires whenever any name/password field changes, so the QR warning can
  // appear as soon as the shipped credentials are edited.
  Listenable _wifiFieldsListenable = Listenable.merge([]);

  PersonalWiFiStep({
    super.saveChanges,
  }) : super(index: id);

  @override
  Future<void> onInit(WidgetRef ref) async {
    await super.onInit(ref);

    _wifiSettings = pnp.getDefaultWiFiSettings();

    if (_wifiSettings!.isSplitMode) {
      // Initialize per-band controllers
      _perBandSsidControllers = {};
      _perBandPasswordControllers = {};
      for (final radio in _wifiSettings!.radios) {
        _perBandSsidControllers![radio.band] =
            TextEditingController(text: radio.ssid);
        _perBandPasswordControllers![radio.band] =
            TextEditingController(text: radio.password);
      }
    } else {
      // Unified mode
      _ssidEditController = TextEditingController();
      _passwordEditController = TextEditingController();
      final primaryRadio = _wifiSettings!.primaryRadio;
      _ssidEditController?.text = primaryRadio?.ssid ?? '';
      _passwordEditController?.text = primaryRadio?.password ?? '';
    }

    _wifiFieldsListenable = Listenable.merge([
      _ssidEditController,
      _passwordEditController,
      ...?_perBandSsidControllers?.values,
      ...?_perBandPasswordControllers?.values,
    ]);

    _checkForEnablingNext(ref);
    canGoNext(saveChanges == null);
  }

  @override
  Future<Map<String, dynamic>> onNext(WidgetRef ref) async {
    if (_wifiSettings?.isSplitMode == true) {
      // Return per-band settings
      final perBandSettings = <String, Map<String, String>>{};
      for (final radio in _wifiSettings!.radios) {
        perBandSettings[radio.band] = {
          'ssid': _perBandSsidControllers![radio.band]!.text,
          'password': _perBandPasswordControllers![radio.band]!.text,
        };
      }
      // Include primary radio values for backward compatibility
      final primaryBand = _wifiSettings!.primaryRadio?.band;
      return {
        'isSplitMode': true,
        'perBandSettings': perBandSettings,
        'ssid': primaryBand != null
            ? _perBandSsidControllers![primaryBand]?.text
            : null,
        'password': primaryBand != null
            ? _perBandPasswordControllers![primaryBand]?.text
            : null,
      };
    } else {
      // Unified mode
      return {
        'ssid': _ssidEditController?.text,
        'password': _passwordEditController?.text,
      };
    }
  }

  @override
  void onDispose() {
    _passwordEditController?.dispose();
    _ssidEditController?.dispose();
    _perBandSsidControllers?.values.forEach((c) => c.dispose());
    _perBandPasswordControllers?.values.forEach((c) => c.dispose());
  }

  @override
  Widget content({
    required BuildContext context,
    required WidgetRef ref,
    Widget? child,
  }) {
    if (_wifiSettings == null) {
      return loadingView();
    }

    if (_wifiSettings!.isSplitMode) {
      return _splitModeContent(context, ref);
    } else {
      return _unifiedModeContent(context, ref);
    }
  }

  Widget _unifiedModeContent(BuildContext context, WidgetRef ref) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildOptionalNotice(context),
        _buildInfoSection(context),
        const AppGap.large2(),
        WiFiSSIDField(
          identifier: 'pnp-wifi-ssid-all',
          controller: _ssidEditController,
          label: loc(context).wifiName,
          hint: loc(context).wifiName,
          onCheckInput: (isValid, input) {
            _checkForEnablingNext(ref);
          },
        ),
        const AppGap.medium(),
        WiFiPasswordField(
          identifier: 'pnp-wifi-password-all',
          controller: _passwordEditController,
          label: loc(context).wifiPassword,
          hint: loc(context).wifiPassword,
          onCheckInput: (isValid, input) {
            _checkForEnablingNext(ref);
          },
        ),
        const AppGap.large5(),
      ],
    );
  }

  Widget _splitModeContent(BuildContext context, WidgetRef ref) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildOptionalNotice(context),
        _buildInfoSection(context),
        const AppGap.large2(),
        for (final radio in _wifiSettings!.radios) ...[
          AppCard(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText.titleMedium(_getBandLabel(radio.band)),
                const AppGap.medium(),
                WiFiSSIDField(
                  identifier:
                      'pnp-wifi-ssid-${pnpWiFiRadioIdentifierKey(radio.radioId)}',
                  controller: _perBandSsidControllers![radio.band],
                  label: loc(context).wifiName,
                  hint: loc(context).wifiName,
                  onCheckInput: (isValid, input) {
                    _checkForEnablingNext(ref);
                  },
                ),
                const AppGap.medium(),
                WiFiPasswordField(
                  identifier:
                      'pnp-wifi-password-${pnpWiFiRadioIdentifierKey(radio.radioId)}',
                  controller: _perBandPasswordControllers![radio.band],
                  label: loc(context).wifiPassword,
                  hint: loc(context).wifiPassword,
                  onCheckInput: (isValid, input) {
                    _checkForEnablingNext(ref);
                  },
                ),
              ],
            ),
          ),
          const AppGap.medium(),
        ],
        const AppGap.large5(),
      ],
    );
  }

  // Personalizing is optional: the shipped WiFi credentials are already
  // secure, so state that up front - before the fields - so users who already
  // have devices on the printed default network know they can just continue.
  Widget _buildOptionalNotice(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.large2),
      child: AppText.bodyMedium(
        loc(context).pnpPersonalizeOptionalInfo,
        maxLines: 10,
      ),
    );
  }

  // Keeping the shipped credentials changes nothing, so a plain reminder is
  // enough - but once a field is edited the printed QR codes are about to stop
  // working, which the user must not miss before saving.
  Widget _buildInfoSection(BuildContext context) {
    return ListenableBuilder(
      listenable: _wifiFieldsListenable,
      builder: (context, _) => _isWiFiChanged()
          ? _buildQRWarningCard(context)
          : _buildDefaultsReminder(context),
    );
  }

  Widget _buildDefaultsReminder(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: AppText.bodySmall(
            loc(context).pnpPersonalizeInfo,
            maxLines: 10,
          ),
        ),
        _buildInfoButton(context),
      ],
    );
  }

  // The same card WiFi Settings shows, so its help button explains the printed
  // QR codes in the same words.
  Widget _buildQRWarningCard(BuildContext context) {
    return WiFiQRWarningCard(message: loc(context).pnpPersonalizeQRWarning);
  }

  // The same help icon the QR warning card uses, so the button keeps its look
  // when the reminder turns into the card.
  Widget _buildInfoButton(BuildContext context) {
    return AppIconButton.noPadding(
      icon: LinksysIcons.help,
      identifier: 'pnp-wifi-help',
      semanticLabel: 'help',
      color: Theme.of(context).colorScheme.primary,
      onTap: () {
        _showDefaultsInfoModal(context);
      },
    );
  }

  // Compares against the credentials the router shipped with, so reverting an
  // edit takes the warning away again.
  bool _isWiFiChanged() {
    final settings = _wifiSettings;
    if (settings == null) {
      return false;
    }
    if (settings.isSplitMode) {
      return settings.radios.any((radio) =>
          _perBandSsidControllers?[radio.band]?.text != radio.ssid ||
          _perBandPasswordControllers?[radio.band]?.text != radio.password);
    }
    final primaryRadio = settings.primaryRadio;
    if (primaryRadio == null) {
      return false;
    }
    return _ssidEditController?.text != primaryRadio.ssid ||
        _passwordEditController?.text != primaryRadio.password;
  }

  String _getBandLabel(String band) {
    if (band.contains('2.4')) return '2.4 GHz';
    if (band.contains('5GHz_2')) return '5 GHz-2';
    if (band.contains('5GHz')) return '5 GHz';
    if (band.contains('6GHz')) return '6 GHz';
    return band.replaceFirst('RADIO_', '');
  }

  @override
  String title(BuildContext context) => loc(context).pnpPersonalizeWiFiTitle;

  void _checkForEnablingNext(WidgetRef ref) {
    bool isValid;

    if (_wifiSettings?.isSplitMode == true) {
      // Validate all bands
      isValid = _wifiSettings!.radios.every((radio) {
        final ssid = _perBandSsidControllers?[radio.band]?.text ?? '';
        final password = _perBandPasswordControllers?[radio.band]?.text ?? '';
        return _validateSSID(ssid) && _validatePassword(password);
      });
    } else {
      // Unified mode
      final ssid = _ssidEditController?.text ?? '';
      final password = _passwordEditController?.text ?? '';
      isValid = _validateSSID(ssid) && _validatePassword(password);
    }

    if (isValid) {
      pnp.setStepStatus(index, status: StepViewStatus.data);
    } else {
      pnp.setStepStatus(index, status: StepViewStatus.error);
    }
  }

  bool _validateSSID(String ssid) {
    final InputValidator wifiSSIDValidator = InputValidator([
      RequiredRule(),
      NoSurroundWhitespaceRule(),
      LengthRule(min: 1, max: 32),
      WiFiSsidRule(),
    ]);
    return wifiSSIDValidator.validate(ssid);
  }

  bool _validatePassword(String password) {
    final InputValidator wifiPasswordValidator = InputValidator([
      LengthRule(min: 8, max: 64),
      NoSurroundWhitespaceRule(),
      AsciiRule(),
      WiFiPSKRule(),
    ]);
    return wifiPasswordValidator.validate(password);
  }

  _showDefaultsInfoModal(BuildContext context) {
    return showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: SizedBox(
              width: 400.0,
              child: AppText.titleLarge(
                  loc(context).modalPnpWiFiDefaultsInfoTitle)),
          actions: [
            AppTextButton(
              loc(context).close,
              identifier: 'pnp-wifi-info-close',
              onTap: () {
                context.pop();
              },
            ),
          ],
          // The body holds six paragraphs, which can exceed the viewport on
          // short screens or in locales with longer copy. Scroll the body only,
          // so the title and the Close action stay visible.
          content: SizedBox(
            width: 400.0,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText.bodyMedium(loc(context).modalPnpWiFiOptionalDesc1),
                  const AppGap.medium(),
                  AppText.bodyMedium(loc(context).modalPnpWiFiOptionalDesc2),
                  const AppGap.medium(),
                  AppText.bodyMedium(
                      loc(context).modalPnpWiFiDefaultsInfoDesc1),
                  const AppGap.medium(),
                  AppText.bodyMedium(
                      loc(context).modalPnpWiFiDefaultsInfoDesc2),
                  const AppGap.medium(),
                  AppText.bodyMedium(
                      loc(context).modalPnpWiFiDefaultsInfoDesc3),
                  const AppGap.medium(),
                  AppText.bodyMedium(
                      loc(context).modalPnpWiFiDefaultsInfoDesc4),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
