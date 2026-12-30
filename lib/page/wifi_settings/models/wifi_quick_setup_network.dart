import 'package:equatable/equatable.dart';

/// Aggregated WiFi network model for Quick Setup mode.
///
/// Represents all main networks (or all guest networks) as a single
/// editable unit. Mutations fan out to all [ssidInstancePaths] /
/// [apInstancePaths] via `updateMany`.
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

  /// SSID instance paths for all networks in the group.
  final List<String> ssidInstancePaths;

  /// AccessPoint instance paths for all networks in the group
  /// (only those that have a matched AP).
  final List<String> apInstancePaths;

  const WifiQuickSetupNetwork({
    required this.isGuest,
    required this.ssid,
    required this.securityMode,
    required this.keyPassphrase,
    required this.supportedSecurityModes,
    required this.ssidInstancePaths,
    required this.apInstancePaths,
  });

  @override
  List<Object?> get props => [
        isGuest,
        ssid,
        securityMode,
        keyPassphrase,
        supportedSecurityModes,
        ssidInstancePaths,
        apInstancePaths,
      ];
}
