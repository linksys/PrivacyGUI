import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/generated/dhcp_reservations.g.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/page/_shared/services/empty_row.dart';
import 'package:privacy_gui/page/_shared/utils/lan_dhcp_pool_pick.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/models/dhcp_reservation_ui_model.dart';
import 'package:privacy_gui/page/_shared/services/batch_tally.dart';
import 'package:privacy_gui/page/_shared/services/refused_add_service.dart';

final uspDhcpServiceProvider = Provider<UspDhcpService>(
  (ref) => UspDhcpService(ref.read(uspClientProvider)!),
);

/// Service layer for DHCP Reservations — encapsulates codegen CRUD + transform.
class UspDhcpService {
  final UspClient _usp;

  UspDhcpService(this._usp);

  // ---------------------------------------------------------------------------
  // CRUD
  // ---------------------------------------------------------------------------

  /// Fetch DHCP reservations and transform to UI models.
  Future<List<DhcpReservationUIModel>> fetchReservations() async {
    try {
      final pool = _lanPool(await DhcpReservations.fetch(_usp));
      // A row with every value blank is no reservation (0.17 dropped it).
      return (pool?.staticAddresses ?? const <DhcpReservation>[])
          .where((r) => !isEmptyDhcpReservation(r))
          .map((r) => DhcpReservationUIModel(
                rowId: uspRowId(r.instancePath),
                mac: r.chaddr,
                ip: r.yiaddr,
                enable: r.enable,
                name: r.name ?? '',
              ))
          .toList();
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
  }

  /// The name to write for a new reservation, or null to leave the leaf out.
  ///
  /// `''` is not sent on an Add: dhcpmngr without linksys/feed_usp#101 counts
  /// it as a name in its uniqueness check (linksys/feed_usp#54,
  /// usp_framework#89) and refuses it. An edit does send `''`, to clear a
  /// name (see [saveBatch]).
  static String? _nameToSend(String name) => name.isEmpty ? null : name;

  /// A refusal that carries one of dhcpmngr's messages, as an
  /// [InvalidInputError] whose `field` is that message, so the page can show
  /// the check FW applied. Null for any other failure.
  static InvalidInputError? _refusalOf(List<UspErrorDetail> failures) {
    final refusal = refusalNameIn(failures, DhcpReservationRefusalNames.all);
    if (refusal == null) return null;
    return InvalidInputError(
      field: refusal.name,
      code: refusal.detail.errorCode,
      detail: refusal.detail.errorMessage,
    );
  }

  /// [error], or the named refusal it carries ([_refusalOf]).
  static ServiceError _named(ServiceError error) => switch (error) {
        UspCompleteFailureError(:final failures) ||
        UspPartialFailureError(:final failures) =>
          _refusalOf(failures) ?? error,
        _ => error,
      };

  /// The LAN pool's reservation table, or null when the router lists none.
  static DhcpReservationPool? _lanPool(DhcpReservations reservations) =>
      lanDhcpPoolOf(reservations.items, (p) => p.alias);

  /// The path new reservations are added under: the LAN pool's.
  Future<String> _lanPoolPath() async {
    final pool = _lanPool(await DhcpReservations.fetch(_usp));
    if (pool == null) {
      throw const ResourceNotFoundError(
          detail: 'No DHCP pool with Alias $lanDhcpPoolAlias on the router');
    }
    return pool.instancePath;
  }

  // ---------------------------------------------------------------------------
  // Immediate mutations (Dashboard card / Device Detail — single operations)
  // ---------------------------------------------------------------------------

  /// Toggle a single reservation's enable state.
  Future<void> immediateToggle(RowId row, bool enable) async {
    try {
      final result = await DhcpReservations.updateStaticAddresses(
        _usp,
        [DhcpReservationUpdate(instancePath: row.serviceValue, enable: enable)],
      );
      final parsed = UspResultParser.parseSetResult(result);
      switch (parsed) {
        case UspSuccess():
          break;
        case UspPartialSuccess(
            :final errorSummary,
            :final successes,
            :final failures
          ):
          throw UspPartialFailureError(
            summary: 'DHCP toggle partial failure: $errorSummary',
            successPaths: successes.map((s) => s.requestedPath).toList(),
            failures: failures,
          );
        case UspFailure(:final errorSummary, :final errors):
          throw UspCompleteFailureError(
            summary: 'DHCP toggle failed: $errorSummary',
            failures: errors,
          );
      }
    } catch (e) {
      if (e is ServiceError) rethrow;
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Add a single reservation immediately.
  Future<void> immediateAdd({
    required String mac,
    required String ip,
    bool enable = true,
    String name = '',
  }) async {
    try {
      final result = await DhcpReservations.addStaticAddresses(_usp, [
        DhcpReservationAdd(
          parentInstancePath: await _lanPoolPath(),
          enable: enable,
          chaddr: mac,
          yiaddr: ip,
          name: _nameToSend(name),
        ),
      ]);
      final parsed =
          await parseAddRemovingRefusedRows(_usp, result, tag: '[DHCP]');
      switch (parsed) {
        case UspSuccess():
          break;
        case UspPartialSuccess(
            :final errorSummary,
            :final successes,
            :final failures
          ):
          throw UspPartialFailureError(
            summary: 'DHCP add partial failure: $errorSummary',
            successPaths: successes.map((s) => s.requestedPath).toList(),
            failures: failures,
          );
        case UspFailure(:final errorSummary, :final errors):
          throw UspCompleteFailureError(
            summary: 'DHCP add failed: $errorSummary',
            failures: errors,
          );
      }
    } catch (e) {
      if (e is ServiceError) throw _named(e);
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Delete a single reservation immediately.
  Future<void> immediateDelete(RowId row) async {
    try {
      final result = await DhcpReservations.deleteStaticAddresses(
          _usp, [row.serviceValue]);
      final parsed = UspResultParser.parseDeleteResult(result);
      switch (parsed) {
        case UspSuccess():
          break;
        case UspPartialSuccess(
            :final errorSummary,
            :final successes,
            :final failures
          ):
          throw UspPartialFailureError(
            summary: 'DHCP delete partial failure: $errorSummary',
            successPaths: successes.map((s) => s.requestedPath).toList(),
            failures: failures,
          );
        case UspFailure(:final errorSummary, :final errors):
          throw UspCompleteFailureError(
            summary: 'DHCP delete failed: $errorSummary',
            failures: errors,
          );
      }
    } catch (e) {
      if (e is ServiceError) rethrow;
      throw mapUspErrorToServiceError(e);
    }
  }

  // ---------------------------------------------------------------------------
  // Batch save
  // ---------------------------------------------------------------------------

  /// Batch save: diff original vs current, execute delete/add/update.
  ///
  /// Every step is sent and recorded in a [BatchTally], which throws at the
  /// end: a [UspCompleteFailureError] when no step wrote anything, and a
  /// [UspPartialFailureError] when one did. A failure carrying one of
  /// dhcpmngr's messages ([DhcpReservationRefusalNames], linksys/FWDEV#211)
  /// is thrown instead as an [InvalidInputError] whose `field` is that
  /// message ([_named]). The notifier's `save` reads the router again either
  /// way.
  ///
  /// This used to be lenient: a partial result without a name was only logged
  /// and the save read as saved. Since usp-client 0.14.0 a refused reservation
  /// Add answers a partial success (linksys/usp_framework#114), so that
  /// leniency would have reported a refusal as saved, and a complete failure
  /// thrown mid-batch would have hidden a Delete that had already landed.
  Future<({int added, int updated, int deleted})> saveBatch({
    required List<DhcpReservationUIModel> original,
    required List<DhcpReservationUIModel> current,
  }) async {
    try {
      final tally = BatchTally('[DHCP]');

      // 1. Delete (in original, not in current)
      final currentPaths = <String>{
        for (final r in current)
          if (r.rowId != null) r.rowId!.serviceValue,
      };
      final toDelete = original
          .where((r) =>
              r.rowId != null && !currentPaths.contains(r.rowId?.serviceValue))
          .toList();

      // Delete in reverse instance order to avoid firmware renumbering issues
      for (final r in toDelete.reversed) {
        final result = await writeOrUnanswered(() =>
            DhcpReservations.deleteStaticAddresses(
                _usp, [r.rowId!.serviceValue]));
        tally.record('Delete', UspResultParser.parseDeleteResult(result));
      }

      // 2. Add
      final toAdd = current.where((r) => r.rowId == null).toList();
      if (toAdd.isNotEmpty) {
        final poolPath = await _lanPoolPath();
        final result =
            await writeOrUnanswered(() => DhcpReservations.addStaticAddresses(
                  _usp,
                  toAdd
                      .map((r) => DhcpReservationAdd(
                            parentInstancePath: poolPath,
                            enable: r.enable,
                            chaddr: r.mac,
                            yiaddr: r.ip,
                            name: _nameToSend(r.name),
                          ))
                      .toList(),
                ));
        await tally.recordAdd(_usp, 'Add', result);
      }

      // 3. Update (same path, different content)
      final originalByPath = <String, DhcpReservationUIModel>{
        for (final r in original)
          if (r.rowId != null) r.rowId!.serviceValue: r,
      };

      final toUpdate = <DhcpReservationUpdate>[];
      for (final cur in current) {
        if (cur.rowId == null) continue;
        final orig = originalByPath[cur.rowId!.serviceValue];
        if (orig == null) continue;
        if (cur != orig) {
          toUpdate.add(DhcpReservationUpdate(
            instancePath: cur.rowId!.serviceValue,
            enable: cur.enable,
            chaddr: cur.mac,
            yiaddr: cur.ip,
            // Only a changed name: an unchanged one is not re-checked against
            // FW's uniqueness rule. A cleared name is sent as '', or the
            // router keeps the old one (#2060, linksys/FWDEV#305).
            name: cur.name == orig.name ? null : cur.name,
          ));
        }
      }

      if (toUpdate.isNotEmpty) {
        final result = await writeOrUnanswered(
            () => DhcpReservations.updateStaticAddresses(_usp, toUpdate));
        tally.record('Update', UspResultParser.parseSetResult(result));
      }

      tally.throwIfAnyFailed();

      return (
        added: toAdd.length,
        updated: toUpdate.length,
        deleted: toDelete.length,
      );
    } catch (e) {
      if (e is ServiceError) throw _named(e);
      throw mapUspErrorToServiceError(e);
    }
  }
}
