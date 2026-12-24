/// Why the router refused part of a write, when it said why: what a
/// `WriteRefusal` carries, and what `localizeServiceError` turns into the
/// message the user can act on (#2169).
///
/// Neutral: the names the firmware writes for these, and where in its answer
/// it writes them, are the USP layer's to read
/// (`lib/core/usp/errors/usp_refusal_reason.dart`). Port Forwarding, Port
/// Triggering, DMZ and Firewall share the first eight; the IPv6 Port Service
/// shares three of them and adds the last four (linksys/FWDEV#204). Static
/// routes, WAN settings and DHCP reservations name their own checks, and their
/// services turn those into an `InvalidInputError` for the field instead.
enum RefusalReason {
  /// Ports overlap another rule on the same protocol (`Both` counts as TCP
  /// and UDP).
  rulesOverlap,

  /// The list is full.
  tooManyRules,

  /// The rule's device address is not a LAN host.
  invalidInternalServerIpAddress,

  /// The description is longer than the router keeps: 32 bytes for NAT
  /// rules, 64 for IPv6 port services.
  descriptionTooLong,

  /// The DMZ host's IP address is not valid.
  invalidDestinationIpAddress,

  /// The DMZ host's MAC address is not valid.
  invalidDestinationMacAddress,

  /// The DMZ host is set by both IP and MAC; the other one must be cleared
  /// first.
  multipleDestinations,

  /// The DMZ source range is a reserved one.
  invalidSourceRestriction,

  /// An IPv6 port service with no port.
  noPortRanges,

  /// An IPv6 port service whose start port is above its end port.
  invalidPortRange,

  /// An IPv6 port service with a port above 65535.
  invalidPort,

  /// Another firewall rule already has this description. FL-WRT finds a rule
  /// by its name, so names are unique across every firewall rule.
  descriptionInUse,

  /// The router named no reason, or one this app does not know.
  unknown,
}
