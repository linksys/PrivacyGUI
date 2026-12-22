import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/generated/connected_devices_operations.g.dart';

final uspNodeRemovalServiceProvider = Provider<UspNodeRemovalService>(
  (ref) => UspNodeRemovalService(ref.read(uspClientProvider)!),
);

/// Removes the controller's record of a mesh node that has left the network
/// (#2117, FWDEV#322).
///
/// The command acts on the controller's `Device.Hosts` table only. The node's
/// own settings are untouched, so a removed node that is powered on again
/// with its mesh credentials rejoins and is listed again. A node that must
/// forget the mesh is factory-reset first, and its record removed once it has
/// left DataElements, because the controller refuses to remove a node it
/// still lists.
class UspNodeRemovalService {
  final UspClient _usp;

  UspNodeRemovalService(this._usp);

  /// Removes the `Device.Hosts` record of [macAddress], a mesh node that no
  /// DataElements Device lists.
  ///
  /// Returns when the record is gone: the output `Status` is `Removed`, or
  /// `NotFound` when there was no record for that MAC, which leaves the same
  /// table. The firmware parses the MAC into bytes before comparing it
  /// (feed_usp hostmngr patch 9002), so its case does not matter.
  ///
  /// A refused call throws [UspCompleteFailureError] with the router's code:
  /// 7002 while DataElements still lists the node, or the MAC is an online
  /// client; 7022 when the mesh state could not be read or the removal could
  /// not be completed or saved, which is worth a retry; 7004 for a MAC that is
  /// not `xx:xx:xx:xx:xx:xx`. Any other `Status` throws [UnexpectedError]:
  /// the definition names only the two above.
  Future<void> removeHost(String macAddress) async {
    final Map<String, dynamic> output;
    try {
      output = await ConnectedDevicesOperations.removeHost(
        _usp,
        macAddress: macAddress,
      );
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
    final status = output['Status'];
    if (status == 'Removed' || status == 'NotFound') return;
    throw UnexpectedError(
      detail: 'RemoveHost for $macAddress replied Status $status',
    );
  }
}
