import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/localizations/service_error_localizations.dart';
import 'package:privacy_gui/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/admin/views/dialogs/confirm_action_dialog.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_in_force_notifier.dart';

/// Turns Instant Privacy [on] or off from Live's protection popup (#2180,
/// decision 4), after a confirmation that says what it does against
/// [filter], the filter in force: on, the Wi‑Fi devices online now,
/// [onlineWifiMacs], become the allowed list, and every other Wi‑Fi device is
/// kept off, every one of them when none is online; a MAC Filtering list in
/// force is replaced. Off, every Wi‑Fi device can join again.
///
/// Written at once, as a Block from the map is (decision 5). [context] is kept
/// past the dialog, so it has to be one that outlives the popup that asked.
Future<void> confirmAndSetInstantPrivacy(
  BuildContext context,
  WidgetRef ref, {
  required bool on,
  required MacFilterData filter,
  required List<String> onlineWifiMacs,
}) async {
  final l = loc(context);
  final message = on
      ? [
          // The one consequence a viewer must not miss leads.
          if (onlineWifiMacs.isEmpty)
            l.liveInstantPrivacyOnNoneMessage
          else
            l.liveInstantPrivacyOnMessage(onlineWifiMacs.length),
          if (filter.mode == MacFilterMode.deny)
            l.liveInstantPrivacyReplacesMacFilter(l.macFilter),
        ].join('\n\n')
      : l.liveInstantPrivacyOffMessage;

  final confirmed = await showConfirmActionDialog(
    context,
    title: on
        ? l.liveInstantPrivacyOnTitle(l.instantPrivacy)
        : l.liveInstantPrivacyOffTitle(l.instantPrivacy),
    message: message,
    confirmLabel: on ? l.turnOn : l.turnOff,
  );
  if (confirmed != true || !context.mounted) return;

  try {
    await doSomethingWithSpinner(
      context,
      ref
          .read(macFilterInForceProvider.notifier)
          .setInstantPrivacy(on: on, onlineWifiMacs: onlineWifiMacs),
    );
    // The stations kept off drop off; the map picks that up on a read.
    ref.read(devicesDataProvider.notifier).refetch();
    if (context.mounted) showSuccessSnackBar(context, l.changesSaved);
  } on ServiceError catch (e) {
    if (context.mounted) {
      showFailedSnackBar(context, localizeServiceError(context, e));
    }
  }
}
