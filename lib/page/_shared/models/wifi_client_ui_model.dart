import 'package:equatable/equatable.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';

/// Presentation-layer model for a WiFi associated device.
///
/// Contains only the fields that Views and UI helpers need.
/// Decouples the UI from the codegen `WifiClient` type.
class WifiClientUIModel extends Equatable with DiagnosticLoggable {
  final String macAddress;
  final int signalStrength; // RSSI in dBm
  final int noise; // noise floor in dBm

  /// The rates of the client's last data, down and up, in kbps: the app's
  /// unit for link rates, the router's too, so nothing converts them (#2190).
  final int downlinkKbps;
  final int uplinkKbps;

  final bool active;

  const WifiClientUIModel({
    required this.macAddress,
    required this.signalStrength,
    required this.noise,
    required this.downlinkKbps,
    required this.uplinkKbps,
    required this.active,
  });

  @override
  String get diagnosticName => 'WifiClientUIModel';

  @override
  Map<String, Object?> get namedProps => {
        'macAddress': macAddress,
        'signalStrength': signalStrength,
        'noise': noise,
        'downlinkKbps': downlinkKbps,
        'uplinkKbps': uplinkKbps,
        'active': active,
      };
}
