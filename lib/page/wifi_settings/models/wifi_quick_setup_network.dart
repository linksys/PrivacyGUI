import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/data/row_id.dart';

/// Aggregated WiFi network model for Quick Setup mode.
///
/// Represents all main networks (or all guest networks) as a single
/// editable unit. Mutations fan out to all [ssidRows] / [apRows] via
/// `updateMany`.
class WifiQuickSetupNetwork extends Equatable {
  /// Whether this group represents guest networks.
  final bool isGuest;

  /// The name every network in the group has, or `""` when they differ
  /// (#2086).
  final String ssid;

  /// The mode whose Quick Setup save leaves every network in the group with
  /// the mode it has now (6 GHz takes WPA3, see `quickSetupModeOnBand`), or
  /// `""` when no one mode does (#2086).
  final String securityMode;

  /// Passphrase — taken from the first network in the group.
  /// Always rendered as bullet dots in the UI.
  final String keyPassphrase;

  /// The modes a Quick Setup save can write on every network in the group:
  /// those each band offers, after the 6 GHz mapping (`quickSetupModeOnBand`).
  /// On a group without 6 GHz this is the intersection of what each offers.
  /// Ordering follows the first network's list.
  final List<String> supportedSecurityModes;

  /// The SSID of every network in the group.
  final List<RowId> ssidRows;

  /// The AccessPoint of every network in the group that has one.
  final List<RowId> apRows;

  /// The mode tokens that need no passphrase (`wifiOpenSecurityModes`), for
  /// [WifiQuickSetupSettings] to ask (#2189). Not part of equality.
  final Set<String> openSecurityModes;

  /// For each mode the group offers, what a save writes instead on the bands
  /// that do not take it — `6 GHz: WPA3-Personal` under WPA2 (#2086) — as
  /// the Quick Setup card notes it. A mode every band takes has no entry.
  /// Worked out by the service (#2189). Not part of equality.
  final Map<String, String> writtenOnOtherBands;

  const WifiQuickSetupNetwork({
    required this.isGuest,
    required this.ssid,
    required this.securityMode,
    required this.keyPassphrase,
    required this.supportedSecurityModes,
    required this.ssidRows,
    required this.apRows,
    this.openSecurityModes = const {},
    this.writtenOnOtherBands = const {},
  });

  @override
  List<Object?> get props => [
        isGuest,
        ssid,
        securityMode,
        keyPassphrase,
        supportedSecurityModes,
        ssidRows,
        apRows,
      ];
}
