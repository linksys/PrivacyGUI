import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/validator_rules/rules.dart';
import 'package:privacy_gui/validator_rules/input_validators.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/input_field/validator_widget.dart';

class WiFiPasswordField extends ConsumerStatefulWidget {
  /// The field's identifier (constitution 11.3). A step can show several,
  /// one for each band, so the step names each.
  final String identifier;
  final String? label;
  final String? hint;
  final TextEditingController? controller;
  final void Function(bool isValid, String input)? onCheckInput;
  final void Function(String value)? onSubmitted;

  const WiFiPasswordField({
    super.key,
    required this.identifier,
    this.label,
    this.hint,
    this.controller,
    this.onCheckInput,
    this.onSubmitted,
  });

  @override
  ConsumerState<WiFiPasswordField> createState() => _WiFiPasswordFieldState();
}

class _WiFiPasswordFieldState extends ConsumerState<WiFiPasswordField> {
  final InputValidator wifiPasswordValidator = InputValidator([
    RequiredRule(),
    NoSurroundWhitespaceRule(),
    WiFiPasswordRule(ignoreLength: true),
    LengthRule(min: 8, max: 64),
  ]);

  @override
  Widget build(BuildContext context) {
    return AppPasswordField.withValidator(
      identifier: widget.identifier,
      border: const OutlineInputBorder(),
      headerText: widget.label,
      hintText: widget.hint,
      validations: [
        Validation(
            description: loc(context).wifiPasswordLimit,
            validator: LengthRule(min: 8, max: 64).validate),
        Validation(
            description: loc(context).routerPasswordRuleStartEndWithSpace,
            validator: NoSurroundWhitespaceRule().validate),
        Validation(
          description: loc(context).routerPasswordRuleUnsupportSpecialChar,
          validator: (AsciiRule().validate),
        ),
        if (widget.controller?.text.length == 64)
          Validation(
            description: loc(context).wifiPasswordRuleHex,
            validator: WiFiPSKRule().validate,
          ),
      ],
      controller: widget.controller,
      onChanged: (value) {
        final errorKeys = wifiPasswordValidator
            .validateDetail(widget.controller?.text ?? '', onlyFailed: true);
        if (value.isEmpty || errorKeys.isNotEmpty) {
          widget.onCheckInput?.call(false, value);
        } else {
          widget.onCheckInput?.call(true, value);
        }
      },
      onSubmitted: widget.onSubmitted,
    );
  }
}
