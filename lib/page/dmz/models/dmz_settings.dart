import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/framework/has_unconfirmed_rows.dart';
import 'package:privacy_gui/page/dmz/models/dmz_ui_model.dart';

/// User-editable DMZ settings.
///
/// Wraps the [DmzUIModel] (presentation data) and [rowId]
/// (needed for save to decide add vs. update).
class DmzSettings extends Equatable implements HasUnconfirmedRows {
  final DmzUIModel model;

  /// The existing DMZ entry's row, or null if none exists. Opaque above the
  /// service layer.
  final RowId? rowId;

  const DmzSettings({
    required this.model,
    this.rowId,
  });

  const DmzSettings.empty()
      : model = const DmzUIModel.disabled(),
        rowId = null;

  /// True when there is no existing DMZ entry on the router.
  bool get isNewEntry => rowId == null;

  DmzSettings copyWith({
    DmzUIModel? model,
    RowId? rowId,
    bool clearRowId = false,
  }) {
    return DmzSettings(
      model: model ?? this.model,
      rowId: clearRowId ? null : (rowId ?? this.rowId),
    );
  }

  /// A row added on the page has no path until the router creates it (#1212):
  /// while one is here and the read after a save failed, the next save reads
  /// the router before it writes.
  @override
  bool get hasUnconfirmedRows => isNewEntry && model.isEnabled;

  @override
  List<Object?> get props => [model, rowId];
}
