import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/core/usp/models/tr181_path.dart';

/// The [RowId] of the TR-181 row at [path], such as `Device.Firewall.DMZ.2.`.
///
/// - `serviceValue` is [path] exactly as given: what a service writes back,
///   and what diagnostics print.
/// - Equality compares [path] with a trailing dot ([ensureTrailingDot]), so a
///   path with and without it is one row. The Wi-Fi Radio, SSID and
///   AccessPoint tables refer to each other in both spellings.
/// - `shortKey` is the instance number at the end of [path]: what
///   `ruleIdentifierKey` fell back to when it read the path itself (#2168).
RowId uspRowId(String path) => RowId.fromService(
      path,
      identity: ensureTrailingDot(path),
      shortKey: _trailingInstance.firstMatch(path)?.group(1),
    );

/// [uspRowId] of [path], or null when there is no row yet (a model built in
/// the app and not yet written to the router).
RowId? uspRowIdOrNull(String? path) => path == null ? null : uspRowId(path);

/// The instance number at the end of a path, with or without the trailing dot.
final _trailingInstance = RegExp(r'(\d+)\.?$');
