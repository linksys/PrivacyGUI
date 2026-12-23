import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/data/row_id.dart';

/// Presentation Layer Model for admin user info.
class AdminUserUIModel extends Equatable {
  /// The admin user's `Users.User` row. Opaque above the service layer.
  final RowId rowId;
  final String username;
  final bool enable;

  const AdminUserUIModel({
    required this.rowId,
    required this.username,
    required this.enable,
  });

  @override
  List<Object?> get props => [rowId, username, enable];
}
