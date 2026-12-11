import 'package:equatable/equatable.dart';

/// Safe browsing preset — off or OpenDNS Family Shield.
enum SafeBrowsingType { off, openDNS }

/// Presentation Layer Model for safe browsing state.
///
/// Naming follows constitution Section 3.3.4 (class name ends with `UIModel`).
/// Implements [Equatable] per Article XI.
class SafeBrowsingUIModel extends Equatable {
  final SafeBrowsingType type;

  /// Raw DNS value from the router — for display purposes only.
  final String currentDnsServers;

  const SafeBrowsingUIModel({
    required this.type,
    this.currentDnsServers = '',
  });

  /// Reads the preset from the router's raw DNS servers value.
  factory SafeBrowsingUIModel.fromDnsServers(String dnsServers) =>
      SafeBrowsingUIModel(
        type: isOpenDns(dnsServers)
            ? SafeBrowsingType.openDNS
            : SafeBrowsingType.off,
        currentDnsServers: dnsServers,
      );

  bool get isEnabled => type != SafeBrowsingType.off;

  /// OpenDNS FamilyShield, which blocks adult content with no OpenDNS account
  /// (#2096). Not the standard OpenDNS servers, 208.67.222.222 and
  /// 208.67.220.220: those block it only on a network registered to an
  /// OpenDNS account.
  static const _familyShieldDns1 = '208.67.222.123';
  static const _familyShieldDns2 = '208.67.220.123';

  /// The DNS servers value that turns OpenDNS on.
  static const openDnsServers = '$_familyShieldDns1,$_familyShieldDns2';

  /// Returns true if the DNS servers string indicates OpenDNS is active.
  ///
  /// Only FamilyShield counts. A router holding the standard servers, which
  /// 2.x wrote before #2096, reads as off, and turning it on writes
  /// FamilyShield. Opening the page writes nothing.
  static bool isOpenDns(String dnsServers) {
    final first = dnsServers.split(',').firstOrNull?.trim() ?? '';
    return first == _familyShieldDns1;
  }

  @override
  List<Object?> get props => [type, currentDnsServers];
}
