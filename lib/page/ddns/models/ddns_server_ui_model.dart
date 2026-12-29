import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/page/_shared/models/port_forwarding_rule_ui_model.dart';

/// A Dynamic DNS provider the router offers: one enabled
/// `Device.DynamicDNS.Server.{i}` row.
///
/// The provider dropdown lists these in instance order after "Disabled".
/// Nothing about a provider is hard-coded in the app, so a provider the
/// firmware adds as a `Server` row appears without an app release
/// (linksys/FWDEV#191, API contract item 1).
class DdnsServerUIModel extends Equatable {
  /// Which `Server.{i}` row this provider is: what the page chooses, and
  /// what a save hands back to the service as the client's `Server`.
  final RowId rowId;

  /// The label the router gives the provider (`DynDNS`, `No-IP` as shipped).
  final String name;

  const DdnsServerUIModel({required this.rowId, required this.name});

  /// The stable, data-derived key of this provider's dropdown item for E2E
  /// selectors (constitution Article XVI §16.3): a slug of [name], then the
  /// row's instance number, then `unnamed`.
  String get identifierKey => rowIdentifierKey(name, rowId);

  @override
  List<Object?> get props => [rowId, name];
}
