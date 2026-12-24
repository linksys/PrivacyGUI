import 'package:privacy_gui/core/errors/refusal_reason.dart';

/// How the firmware names why it refused a write: the USP side of
/// [RefusalReason].
///
/// linksys/FWDEV#204's firewall and NAT checks put an error name at the start
/// of the refused leaf's USP error message, under a fault code that says only
/// that the value was refused: `ErrorRulesOverlap: external port 18080 is
/// already forwarded.`, code 7012 (measured on FLWRT 2.0.3.26100921,
/// 2026-10-12). The name is the part the user can act on.
///
/// It is read once, where a failure enters the app: `UspResultParser` for a
/// write's envelope and `mapUspErrorToServiceError` for a thrown error. Above
/// the USP layer only the neutral [RefusalReason] is read, never the router's
/// text, and the localizer maps each value to its own message (#2169: the
/// reason moved out of `lib/core/usp/`, and its names stayed here).
///
/// Port Forwarding, Port Triggering, DMZ and Firewall share the first eight
/// names. IPv6 Port Service (FWDEV#204, 2026-10-14) shares three of them and
/// adds the last four. Static routes and WAN settings carry other names and
/// read them in their own services (`refusalNameIn`).
const _errorNames = <RefusalReason, String>{
  RefusalReason.rulesOverlap: 'ErrorRulesOverlap',
  RefusalReason.tooManyRules: 'ErrorTooManyRules',
  RefusalReason.invalidInternalServerIpAddress:
      'ErrorInvalidInternalServerIPAddress',
  RefusalReason.descriptionTooLong: 'ErrorDescriptionTooLong',
  RefusalReason.invalidDestinationIpAddress: 'ErrorInvalidDestinationIPAddress',
  RefusalReason.invalidDestinationMacAddress:
      'ErrorInvalidDestinationMACAddress',
  RefusalReason.multipleDestinations: 'ErrorMultipleDestinations',
  RefusalReason.invalidSourceRestriction: 'ErrorInvalidSourceRestriction',
  RefusalReason.noPortRanges: 'ErrorNoPortRanges',
  RefusalReason.invalidPortRange: 'ErrorInvalidPortRange',
  RefusalReason.invalidPort: 'ErrorInvalidPort',
  RefusalReason.descriptionInUse: 'ErrorDescriptionInUse',
};

/// The name the firmware writes for [reason]; null for
/// [RefusalReason.unknown].
String? refusalErrorName(RefusalReason reason) => _errorNames[reason];

/// The reason [errorMessage] names, or [RefusalReason.unknown].
///
/// The name is matched whole, so `ErrorInvalidPortRange` is never read as
/// `ErrorInvalidPort`. When the WASM client wraps the router's answer in its
/// own transport text (`… Received error response: <message> (code: N)`),
/// the router's message is what follows that marker, and the name is
/// looked for at its start. That wrapper is the only shape a router message
/// takes in a thrown error, which is why `mapUspErrorToServiceError` can
/// read a reason at all; a bare name ends at the client's ` (code: N)`.
RefusalReason refusalReasonOf(String errorMessage) {
  final at = errorMessage.indexOf(_clientWrapper);
  final routerMessage = at < 0
      ? errorMessage
      : errorMessage.substring(at + _clientWrapper.length);
  final name = _leadingName.firstMatch(routerMessage)?.group(1);
  if (name == null) return RefusalReason.unknown;
  for (final MapEntry(key: reason, value: errorName) in _errorNames.entries) {
    if (errorName == name) return reason;
  }
  return RefusalReason.unknown;
}

const _clientWrapper = 'Received error response: ';
final _leadingName = RegExp(r'^(Error[A-Za-z]+)\b');
