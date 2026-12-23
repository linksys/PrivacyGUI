import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/data/row_id.dart';

/// User-editable WiFi Advanced settings.
///
/// Contains the 5 GHz radios' IEEE 802.11h (DFS + TPC) enabled state, the two
/// network-wide mesh steering switches and the network-wide MLO switch.
class WifiAdvancedSettings extends Equatable {
  /// Map of **5 GHz** radio → desired IEEE80211h enabled state: the DFS
  /// switch's radios (LinksysWRT#578, #1973). The 2.4 GHz and 6 GHz radios are
  /// never in it, so the switch neither reflects nor writes them; empty when
  /// the router has no 5 GHz radio, and then there is no DFS card. Keyed by
  /// the radio's row, the same row as `WifiRadioUIModel.rowId`.
  final Map<RowId, bool> ieee80211hByRadio;

  /// `Device.X_LINKSYS_Mesh.ClientSteeringEnabled` (#1661).
  final bool clientSteering;

  /// `Device.X_LINKSYS_Mesh.NodeSteeringEnabled` (#1661).
  final bool nodeSteering;

  /// `Device.X_LINKSYS_Mesh.MLOEnabled` (#1692). Null when the router does not
  /// offer MLO (`DeviceCapability.wifiMlo`), so the tab has no MLO card and a
  /// save never writes the leaf.
  final bool? mloEnabled;

  const WifiAdvancedSettings({
    required this.ieee80211hByRadio,
    this.clientSteering = false,
    this.nodeSteering = false,
    this.mloEnabled,
  });

  const WifiAdvancedSettings.empty()
      : ieee80211hByRadio = const {},
        clientSteering = false,
        nodeSteering = false,
        mloEnabled = null;

  /// True when ALL 5 GHz radios have DFS enabled.
  bool get isDfsEnabled =>
      ieee80211hByRadio.isNotEmpty && ieee80211hByRadio.values.every((v) => v);

  WifiAdvancedSettings copyWith({
    Map<RowId, bool>? ieee80211hByRadio,
    bool? clientSteering,
    bool? nodeSteering,
    bool? mloEnabled,
  }) {
    return WifiAdvancedSettings(
      ieee80211hByRadio: ieee80211hByRadio ?? this.ieee80211hByRadio,
      clientSteering: clientSteering ?? this.clientSteering,
      nodeSteering: nodeSteering ?? this.nodeSteering,
      mloEnabled: mloEnabled ?? this.mloEnabled,
    );
  }

  @override
  List<Object?> get props =>
      [ieee80211hByRadio, clientSteering, nodeSteering, mloEnabled];
}
