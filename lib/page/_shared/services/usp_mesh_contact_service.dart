import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/utils/mesh_backhaul_link.dart';

final uspMeshContactServiceProvider = Provider<UspMeshContactService>((ref) {
  final usp = ref.read(uspClientProvider);
  if (usp == null) {
    throw const ServiceNotInitializedError(detail: 'USP service not available');
  }
  return UspMeshContactService(usp);
});

/// One read of the mesh's last contacts: the controller's DataElements ID,
/// upper case and null when the router names none, and each listed node's
/// `MultiAPDevice.LastContactTime` by ID (see
/// [UspMeshContactService.lastContacts]).
typedef MeshContacts = ({
  String? controllerId,
  Map<String, DateTime?> lastContacts,
});

/// Reads when the controller last heard from each mesh node, the one value
/// that tells a restarted node is back (#2021).
///
/// Measured on the bench (2.0.5): `MultiAPDevice.LastContactTime` stops 1 to
/// 4 s after a node's reboot is accepted and advances again only once the
/// node has rejoined DataElements. Neither of the other candidates can tell:
/// the controller keeps a silent node's `Network.Device` row for 125 s, so the
/// row is there while the node is down and can be dropped after it is back,
/// and a node's Hosts row read `Active` throughout a 72 s outage.
class UspMeshContactService {
  final UspClient _usp;

  UspMeshContactService(this._usp);

  static const _devices = 'Device.WiFi.DataElements.Network.Device.';
  static const _controllerId = 'Device.WiFi.DataElements.Network.ControllerID';

  static final _idKey =
      RegExp(r'^Device\.WiFi\.DataElements\.Network\.Device\.(\d+)\.ID$');
  static final _contactKey = RegExp(
      r'^Device\.WiFi\.DataElements\.Network\.Device\.(\d+)\.MultiAPDevice\.LastContactTime$');

  /// Each node DataElements lists now, by ID in upper case, with its
  /// `MultiAPDevice.LastContactTime` on the router's clock (null when the
  /// node reports none, or reports the epoch), and which of them is the
  /// controller: its own row is restamped every 2 s, so its time is the
  /// router's clock now.
  ///
  /// A fresh read, not the devices the topology last read: a restart is
  /// followed every few seconds, and a cached answer would hold a value the
  /// router has moved on from. Everything is read in one GET, so an ID and its
  /// time come from the same instance even when DataElements renumbers its
  /// rows, as it does on every rejoin.
  Future<MeshContacts> lastContacts() async {
    final Map<String, dynamic> values;
    try {
      values = await _usp.get(
        [
          _controllerId,
          '$_devices*.ID',
          '$_devices*.MultiAPDevice.LastContactTime',
        ],
        fresh: true,
      );
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
    final ids = <String, String>{};
    final contacts = <String, DateTime?>{};
    for (final MapEntry(:key, :value) in values.entries) {
      if (_idKey.firstMatch(key) case final match?) {
        final id = value?.toString().trim() ?? '';
        if (id.isNotEmpty) ids[match.group(1)!] = id.toUpperCase();
      } else if (_contactKey.firstMatch(key) case final match?) {
        contacts[match.group(1)!] =
            nonEpoch(DateTime.tryParse(value?.toString().trim() ?? ''));
      }
    }
    final controller = values[_controllerId]?.toString().trim() ?? '';
    return (
      controllerId: controller.isEmpty ? null : controller.toUpperCase(),
      lastContacts: {
        for (final MapEntry(key: instance, value: id) in ids.entries)
          id: contacts[instance],
      },
    );
  }
}
