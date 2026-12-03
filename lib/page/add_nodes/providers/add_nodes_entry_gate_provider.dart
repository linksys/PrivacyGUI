import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_ota_install_progress.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_auto_update_data_provider.dart';

/// Whether add nodes may open now: not while the router updates its firmware
/// (#2017, PRODUCT_MANAGEMENT#124 REQ-17).
///
/// Asked by every way into add nodes at the moment it is tapped, so the answer
/// is the router's state then. The app's own reading of `fwup_state`
/// ([firmwareAutoUpdateDataProvider]) is taken at login and refreshed only by
/// the dashboard, so an update the router started by itself after login would
/// otherwise go unseen; [mayOpen] reads it again.
///
/// "Updating" is [FirmwareOtaInstallProgress.isInstalling]: downloading,
/// installing, rebooting, or a value this build does not know, which cannot be
/// ruled out being a flash. Not the banner's `isBusy`: that counts the routine
/// check (`fwup_state` 1) the router runs by itself, after which no reboot
/// follows, and leaves out 5, after which one does.
///
/// Only the router's own `fwup_state` is read, so a child node's update never
/// blocks adding another node.
final addNodesEntryGateProvider =
    Provider<AddNodesEntryGate>((ref) => AddNodesEntryGate(ref));

class AddNodesEntryGate {
  AddNodesEntryGate(this._ref);

  final Ref _ref;

  /// Reads `fwup_state` again and answers whether add nodes may open.
  ///
  /// The read goes through the shared L1 on purpose: a fresh reading is the
  /// dashboard's too, so its firmware banner is current after the tap. A read
  /// that fails leaves that L1 in error, which the banner already reads as
  /// "nobody knows" and offers nothing on — the truth about a router that did
  /// not answer.
  ///
  /// A read that fails answers yes: it says nothing about an update, and the
  /// flow's own first read reports a router it cannot reach, as it did before
  /// this check existed.
  Future<bool> mayOpen() async {
    try {
      final reading =
          await _ref.read(firmwareAutoUpdateDataProvider.notifier).refresh();
      final updating = FirmwareOtaInstallProgress.from(reading).isInstalling;
      if (updating) {
        logger.i('[AddNodes] not opened: the router is updating its firmware '
            '(fwup_state ${reading.rawState})');
      }
      return !updating;
    } on ServiceError catch (e) {
      logger.w('[AddNodes] fwup_state could not be read, opening anyway: $e');
      return true;
    }
  }
}
