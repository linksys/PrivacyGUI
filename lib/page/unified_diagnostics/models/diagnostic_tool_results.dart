/// The results of the manual diagnostic tools and the guided flows' pings and
/// lookups: plain models, read from the router's answers by the diagnostics
/// services (`services/diagnostic_tool_result_readers.dart`), so nothing above
/// the services sees the Operate's answer (constitution Section 5.4.5, #2170).
library;

/// Why a ping ended without completing, read from its `Status`.
///
/// TR-181 names three failures for `IPPing()`: `Error_CannotResolveHostName`,
/// `Error_Internal` and `Error_Other`. Only the first says something the user
/// can act on, so the other two are [other], and so is a refusal that came
/// back as the OperationComplete (`cmd_failure`). A refusal in the Operate's
/// own response never gets here: it throws a `ServiceError` instead.
enum PingFailureReason { cannotResolveHostName, other }

/// A ping's result, as the router reported it.
class PingResult {
  final String host;
  final int successCount;
  final int failureCount;
  final int avgResponseTime;
  final int minResponseTime;
  final int maxResponseTime;

  /// The router's `Status`, shown as it is. What it means is [isComplete] and
  /// [hostNameUnresolved], which the service reads from it (#2189).
  final String status;

  /// Whether the ping ran to the end. Set by the service.
  final bool isComplete;

  /// Whether it ended because the host name did not resolve. Set by the
  /// service.
  final bool hostNameUnresolved;

  const PingResult({
    required this.host,
    required this.successCount,
    required this.failureCount,
    required this.avgResponseTime,
    required this.minResponseTime,
    required this.maxResponseTime,
    required this.status,
    this.isComplete = false,
    this.hostNameUnresolved = false,
  });
  int get totalCount => successCount + failureCount;
  double get successRate =>
      totalCount > 0 ? successCount / totalCount * 100 : 0;

  /// Whether the response times are measurements. With no reply the firmware
  /// still fills them, with placeholders such as `MinimumResponseTime` 9999,
  /// and showing those reads as a measured `Min 9999ms` (#2049 item 6).
  bool get hasMeasurements => successCount > 0;

  /// Why the ping did not complete, or null when it did. A completed ping
  /// that lost every packet has none: that is a measurement, not a failure.
  PingFailureReason? get failureReason => isComplete
      ? null
      : hostNameUnresolved
          ? PingFailureReason.cannotResolveHostName
          : PingFailureReason.other;
}

/// An NSLookup's result, as the router reported it: its status, and one
/// [NsLookupAnswer] per answer, in the router's order.
class NsLookupResult {
  final String hostName;

  /// The router's `Status`, shown as it is. Whether the lookup ran to the end
  /// is [isComplete], which the service reads from it (#2189).
  final String status;
  final int successCount;
  final List<NsLookupAnswer> answers;

  /// Whether the lookup ran to the end. Set by the service.
  final bool isComplete;

  const NsLookupResult({
    required this.hostName,
    required this.status,
    required this.successCount,
    required this.answers,
    this.isComplete = false,
  });
  bool get hasAnswers => answers.any((a) => a.ipAddresses.isNotEmpty);
}

/// A single answer entry in an NSLookup result.
class NsLookupAnswer {
  final int index;

  /// The router's `Status` for this answer. Whether it succeeded is
  /// [succeeded], which the service reads from it (#2189).
  final String status;
  final String answerType;
  final String hostNameReturned;
  final List<String> ipAddresses;
  final String dnsServerIp;
  final int responseTimeMs;

  /// Whether the router reports this answer a success. Set by the service.
  final bool succeeded;

  const NsLookupAnswer({
    required this.index,
    required this.status,
    required this.answerType,
    required this.hostNameReturned,
    required this.ipAddresses,
    required this.dnsServerIp,
    required this.responseTimeMs,
    this.succeeded = false,
  });

  bool get isOk => succeeded && ipAddresses.isNotEmpty;
}

/// A single hop in a traceroute result.
class TracerouteHop {
  final int hopNumber;
  final String host;
  final String hostAddress;
  final List<int> rtTimes;

  const TracerouteHop({
    required this.hopNumber,
    required this.host,
    required this.hostAddress,
    required this.rtTimes,
  });

  int get avgRoundTrip => rtTimes.isNotEmpty
      ? (rtTimes.reduce((a, b) => a + b) / rtTimes.length).round()
      : 0;
}

/// A traceroute's result, as the router reported it: one [TracerouteHop]
/// per hop, in hop order.
class TracerouteResult {
  final String host;

  /// The router's `Status`, shown as it is. Whether the trace ran to the end is
  /// [isComplete], which the service reads from it (#2189).
  final String status;
  final List<TracerouteHop> hops;

  /// Whether the trace ran to the end. Set by the service.
  final bool isComplete;

  const TracerouteResult({
    required this.host,
    required this.status,
    required this.hops,
    this.isComplete = false,
  });
}
