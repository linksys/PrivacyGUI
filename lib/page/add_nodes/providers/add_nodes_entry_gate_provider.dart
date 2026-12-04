import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_ota_install_progress.dart';
import 'package:privacy_gui/page/firmware_update/services/usp_firmware_update_service.dart';

/// Whether add nodes may open now: not while the router updates its firmware
/// (#2017, PRODUCT_MANAGEMENT#124 REQ-17).
///
/// Asked by every way into add nodes at the moment it is tapped, so the answer
/// is the router's state then: the app's own reading of `fwup_state` is taken
/// at login and re-read only by the dashboard, so an update the router started
/// by itself after login would otherwise go unseen.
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

  /// How long a tap waits for the router before add nodes opens anyway. A read
  /// is under a second on a router that answers; past this, it is treated as a
  /// read that failed.
  static const readLimit = Duration(seconds: 5);

  /// Whether a tap is already asking. One at a time, across every entry: each
  /// tap waits on a read before it opens anything, so without this a double
  /// tap would read twice and push add nodes twice — what `NavTapGuard` stops
  /// for the detail links (#1445), here across the wait.
  bool _asking = false;

  /// Reads `fwup_state` again and answers whether add nodes may open, or null
  /// when an earlier tap is still asking, and this one should do nothing.
  ///
  /// **From the service, not through `firmwareAutoUpdateDataProvider`.** That
  /// L1 is what the Administration page's auto-update switch and the
  /// dashboard's firmware banner show, and both withhold themselves while it
  /// is an error, which only the dashboard clears. Refreshed from here, one
  /// slow read on a tap would take the switch away for the rest of the
  /// session; and a reading published from here could land after the switch's
  /// own write of the policy and put the old one back. The firmware install
  /// reads the service for the same reason (`firmware_install_service.dart`).
  ///
  /// A read that fails or does not answer within [readLimit] answers yes: it
  /// says nothing about an update, and the flow's own first read reports a
  /// router it cannot reach, as it did before this check existed.
  Future<bool?> mayOpen() async {
    if (_asking) return null;
    _asking = true;
    try {
      final reading = await _ref
          .read(uspFirmwareUpdateServiceProvider)
          .fetchAutoUpdate()
          .timeout(readLimit,
              onTimeout: () => throw TimeoutError(
                  detail: 'fwup_state did not answer in '
                      '${readLimit.inSeconds} s'));
      final updating = FirmwareOtaInstallProgress.from(reading).isInstalling;
      if (updating) {
        logger.i('[AddNodes] not opened: the router is updating its firmware '
            '(fwup_state ${reading.rawState})');
      }
      return !updating;
    } on ServiceError catch (e) {
      // A TimeoutError past [readLimit] included.
      logger.w('[AddNodes] fwup_state could not be read, opening anyway: $e');
      return true;
    } finally {
      _asking = false;
    }
  }
}
