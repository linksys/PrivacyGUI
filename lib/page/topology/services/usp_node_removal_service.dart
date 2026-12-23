import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/generated/connected_devices_operations.g.dart';

final uspNodeRemovalServiceProvider = Provider<UspNodeRemovalService>((ref) {
  final usp = ref.read(uspClientProvider);
  if (usp == null) {
    throw const ServiceNotInitializedError(detail: 'USP service not available');
  }
  return UspNodeRemovalService(usp);
});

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
  /// table. A reply with no `Status` is taken as the command done, as
  /// `UspAdminService` takes one for a whole-network command: a refused
  /// Operate throws instead of answering (`UspClient.extractOperateResult`),
  /// and the refetch after it shows what the table holds. hostmngr patch
  /// 9002 fills `Status` on every success, so this is not expected.
  ///
  /// The case of [macAddress] does not matter, though Hosts reports it in
  /// lower case and a node's ID is upper case. In feed_usp's hostmngr patch
  /// 9002 the command checks the format with `isxdigit`, and hostmngr parses
  /// the MAC into bytes with `hwaddr_aton` and compares bytes (`memcmp`),
  /// against the DataElements IDs as well, which it parses the same way.
  ///
  /// A refused call throws [UspCompleteFailureError] with the router's code:
  /// 7002 while DataElements still lists the node, or the MAC is an online
  /// client; 7022 when the mesh state could not be read or the removal could
  /// not be completed or saved, which is worth a retry; 7004 for a MAC that is
  /// not `xx:xx:xx:xx:xx:xx`. A `Status` the definition does not name throws
  /// [UspCompleteFailureError] with no code, as `UspAdminService` does for a
  /// whole-network Status it does not know: the router answered, and not with
  /// a removal the definition names.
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
    if (status == null || status == 'Removed' || status == 'NotFound') return;
    throw UspCompleteFailureError(
      summary: 'RemoveHost for $macAddress replied Status $status',
      failures: const [],
    );
  }
}
