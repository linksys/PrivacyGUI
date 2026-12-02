import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/shortcuts/dialogs.dart';
import 'package:privacygui_widgets/widgets/buttons/button.dart';
import 'package:privacygui_widgets/widgets/radios/radio_list.dart';

mixin ProtocolMixin on State {}
String getProtocolTitle(BuildContext context, String key) {
  if (key == 'UDP') {
    return loc(context).udp;
  } else if (key == 'TCP') {
    return loc(context).tcp;
  } else {
    return loc(context).udpAndTcp;
  }
}

/// The key of a protocol in identifiers (constitution 11.3): its JNAP value
/// (`TCP`, `UDP` or `Both`) in lower case, never its translated title.
String protocolIdentifierKey(String protocol) => protocol.toLowerCase();

/// Lets the user pick a protocol. Its identifiers are fixed and start with
/// `protocol-select-`, as another feature's page may show it (issue #1937,
/// Rules): the list `protocol-select`, its items keyed by
/// [protocolIdentifierKey], and the buttons `protocol-select-cancel` and
/// `protocol-select-ok`.
Future<String?> showSelectProtocolModal(
  BuildContext context,
  String value,
) {
  String selected = value;
  return showSimpleAppDialog<String?>(context,
      title: loc(context).channel,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppRadioList<String>(
              identifier: 'protocol-select',
              itemKey: protocolIdentifierKey,
              initial: value,
              mainAxisSize: MainAxisSize.min,
              itemHeight: 56,
              items: ['TCP', 'UDP', 'Both']
                  .map((e) => AppRadioListItem(
                        title: getProtocolTitle(context, e),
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
          identifier: 'protocol-select-cancel',
          onTap: () {
            context.pop();
          },
        ),
        AppTextButton(
          loc(context).ok,
          identifier: 'protocol-select-ok',
          onTap: () {
            context.pop(selected);
          },
        ),
      ]);
}
