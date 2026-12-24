import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';

/// The DataElements node table an LED row's `Name` names a row of.
const _dataElementsDevice = 'Device.WiFi.DataElements.Network.Device.';

/// The key of the LED row whose `Alias` is [alias] and `Name` is [name], or
/// null when neither says which kind of row it is.
///
/// Was `LedRowKey.parse`. It moved here because the `Name` half reads a
/// TR-181 path, which is the service layer's to read (#2168). The `Alias`
/// half, the AL-MAC, stays on the model.
LedRowKey? parseLedRowKey({required String alias, required String name}) {
  for (final kind in LedRowKind.values) {
    final alMac = LedRowKey.alMacFromAlias(alias, kind);
    final dataElementsPath = _dataElementsPathOf(name, kind);
    if (alMac == null && dataElementsPath == null) continue;
    return LedRowKey(
      kind: kind,
      alMac: alMac,
      dataElementsRow: uspRowIdOrNull(dataElementsPath),
    );
  }
  return null;
}

/// `Device.WiFi.DataElements.Network.Device.<n>.` from a `Name` of
/// `Device.WiFi.DataElements.Network.Device.<n>-<type>`, with the trailing
/// dot; null when the Name does not parse.
String? _dataElementsPathOf(String name, LedRowKind kind) {
  final suffix = '-${kind.suffix}';
  if (!name.startsWith(_dataElementsDevice) || !name.endsWith(suffix)) {
    return null;
  }
  final instance =
      name.substring(_dataElementsDevice.length, name.length - suffix.length);
  return int.tryParse(instance) == null
      ? null
      : '$_dataElementsDevice$instance.';
}
