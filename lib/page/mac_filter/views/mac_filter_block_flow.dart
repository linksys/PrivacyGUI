import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/localizations/service_error_localizations.dart';
import 'package:privacy_gui/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/utils/oui_lookup.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/admin/views/dialogs/confirm_action_dialog.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_in_force_notifier.dart';

/// Blocks or unblocks the device with [mac], named [name], after a
/// confirmation that says what the action does against [filter], the filter
/// in force (#2180): it turns MAC Filtering on, or off with the last device;
/// while Instant Privacy is on, it edits the allowed list; it cuts every Wi‑Fi
/// device off when it is Instant Privacy's last; a private address can bring
/// the device back.
///
/// [context] is kept past the dialog, so it has to be one that outlives the
/// menu that asked: the map's owner's, as for a node action.
Future<void> confirmAndApplyMacFilterBlock(
  BuildContext context,
  WidgetRef ref, {
  required String mac,
  required String name,
  required MacFilterBlockAction action,
  required MacFilterData filter,
}) async {
  final l = loc(context);
  final block = action == MacFilterBlockAction.block;
  final message = [
    if (block) ...[
      // The one consequence a viewer must not miss leads.
      if (macFilterBlockCutsOffEveryone(filter, mac))
        l.macFilterBlockCutsOffEveryone(name, l.instantPrivacy),
      l.macFilterBlockMessage(name),
      if (filter.mode == MacFilterMode.disabled)
        l.macFilterBlockTurnsOn(l.macFilter),
      if (filter.mode == MacFilterMode.allow)
        l.macFilterBlockFromAllowed(l.instantPrivacy, name),
      if (OuiLookup.isRandomizedMac(mac)) l.macFilterBlockPrivateMac(name),
    ] else ...[
      l.macFilterUnblockMessage(name),
      if (macFilterAfter(filter, action, mac).mode == MacFilterMode.disabled)
        l.macFilterUnblockTurnsOff(l.macFilter),
      if (filter.mode == MacFilterMode.allow)
        l.macFilterUnblockToAllowed(l.instantPrivacy, name),
    ],
  ].join('\n\n');

  final confirmed = await showConfirmActionDialog(
    context,
    title: block ? l.macFilterBlockTitle(name) : l.macFilterUnblockTitle(name),
    message: message,
    confirmLabel: block ? l.macFilterBlock : l.macFilterUnblock,
  );
  if (confirmed != true || !context.mounted) return;

  try {
    await doSomethingWithSpinner(
      context,
      ref.read(macFilterInForceProvider.notifier).apply(mac, action),
    );
    // A blocked station is disconnected; the map picks that up on a read.
    ref.read(devicesDataProvider.notifier).refetch();
    if (context.mounted) {
      showSuccessSnackBar(context,
          block ? l.macFilterBlockDone(name) : l.macFilterUnblockDone(name));
    }
  } on ServiceError catch (e) {
    if (context.mounted) {
      showFailedSnackBar(context, localizeServiceError(context, e));
    }
  }
}
