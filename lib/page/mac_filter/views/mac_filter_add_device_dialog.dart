import 'package:flutter/material.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_device_ui_model.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_rules.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Opens the shared "add device manually" dialog used by both the MAC Filter
/// and Instant Privacy pages. [onAdd] receives a normalized MAC and performs the
/// local (save-based) add; the dialog itself does the validation and closes on
/// confirm.
///
/// [description] is the line above the field, and it comes from the caller
/// because the two lists do opposite things: MAC Filtering's blocks the
/// devices on it, Instant Privacy's lets only those devices join (#2103).
void showMacFilterAddDeviceDialog({
  required BuildContext context,
  required String description,
  required List<String> existingMacs,
  required List<MacFilterDeviceUIModel> connectedDevices,
  required void Function(String mac) onAdd,
}) {
  final options = connectedDevices
      .map((d) => AppAutoCompleteOption(
            label: d.displayName,
            value: d.mac,
            subtitle: d.ipAddress.isNotEmpty ? d.ipAddress : null,
          ))
      .toList();
  showAppDialog<void>(
    context: context,
    // The field reveals its error on change; a scrim tap must not close the
    // dialog out from under an in-progress edit (#1059).
    barrierDismissible: false,
    builder: (dialogContext) => _AddDeviceDialog(
      description: description,
      existingMacs: existingMacs,
      options: options,
      onAdd: onAdd,
    ),
  );
}

class _AddDeviceDialog extends StatefulWidget {
  const _AddDeviceDialog({
    required this.description,
    required this.existingMacs,
    required this.options,
    required this.onAdd,
  });

  final String description;
  final List<String> existingMacs;
  final List<AppAutoCompleteOption> options;
  final void Function(String mac) onAdd;

  @override
  State<_AddDeviceDialog> createState() => _AddDeviceDialogState();
}

class _AddDeviceDialogState extends State<_AddDeviceDialog> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _canConfirm = ValueNotifier<bool>(false);
  String? _errorKey;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _controller.dispose();
    _focusNode.dispose();
    _canConfirm.dispose();
    super.dispose();
  }

  String? _errorFor(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    final canonical = MacFilterRules.canonicalMac(value);
    if (canonical == null) return 'invalidMacFormat';
    final present =
        widget.existingMacs.map((m) => m.toUpperCase()).contains(canonical);
    if (present) return 'alreadyInList';
    return null;
  }

  /// Re-checks the field's text: the error shown under it, and whether Add is
  /// enabled.
  void _revalidate() {
    final text = _controller.text;
    setState(() => _errorKey = _errorFor(text));
    _canConfirm.value = text.trim().isNotEmpty && _errorKey == null;
  }

  String? _localizedError(BuildContext context) => switch (_errorKey) {
        'invalidMacFormat' => loc(context).invalidMacAddressFormat,
        'alreadyInList' => loc(context).deviceAlreadyInAllowedList,
        _ => null,
      };

  /// The canonical form the value will be added as, while the field holds one
  /// complete, addable MAC in any accepted spelling (#1737). Null for partial
  /// input, a name or an IP — and while an error is shown, which already says
  /// why the value cannot be added.
  String? get _canonicalPreview =>
      _errorKey != null ? null : MacFilterRules.canonicalMac(_controller.text);

  /// On blur, a complete MAC is rewritten to its canonical form (#1737). Only
  /// here, never per keystroke: the field is also the name / IP search box, and
  /// a partial entry cannot be told apart from a name or an IP (#1059).
  void _onFocusChange() {
    if (!mounted || _focusNode.hasFocus) return;
    final text = _controller.text;
    final canonical = MacFilterRules.canonicalMac(text);
    if (canonical == null || canonical == text) return;
    _controller.value = TextEditingValue(
      text: canonical,
      selection: TextSelection.collapsed(offset: canonical.length),
    );
    _revalidate();
  }

  void _confirm() {
    widget.onAdd(MacFilterRules.normalizeMac(_controller.text));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final preview = _canonicalPreview;
    return AppDialog(
      titleText: loc(context).addDeviceManually,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText.bodyMedium(widget.description),
          AppGap.md(),
          AppSelectAutoComplete(
            options: widget.options,
            controller: _controller,
            // Name, MAC and IP as before, plus a MAC typed without its
            // separators (#1737). Each option's value is its MAC.
            matcher: (option, query) =>
                AppSelectAutoComplete.defaultMatcher(option, query) ||
                MacFilterRules.macContains(option.value, query),
            onSelected: (value) {
              _controller.text = value;
              _revalidate();
            },
            child: AppTextField(
              identifier: 'mac-filter-add-mac-input',
              controller: _controller,
              focusNode: _focusNode,
              hintText: loc(context).searchByNameMacIp,
              errorText: _localizedError(context),
              errorDisplayMode: AppErrorDisplayMode.text,
              onChanged: (_) => _revalidate(),
            ),
          ),
          // After the field, never around it: wrapping or re-ordering the field
          // re-parents its semantics node, which blurs the <input> on web (#1736).
          if (preview != null) ...[
            AppGap.xs(),
            AppText.bodySmall(loc(context).macWillBeAddedAs(preview)),
          ],
        ],
      ),
      actions: [
        AppButton.text(
          identifier: 'mac-filter-add-mac-cancel',
          label: loc(context).cancel,
          onTap: () => Navigator.of(context).pop(),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: _canConfirm,
          builder: (context, canConfirm, _) => AppButton.primary(
            identifier: 'mac-filter-add-mac-confirm',
            label: loc(context).add,
            onTap: canConfirm ? _confirm : null,
          ),
        ),
      ],
    );
  }
}
