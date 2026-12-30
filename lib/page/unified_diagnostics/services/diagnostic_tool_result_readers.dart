import 'package:privacy_gui/core/usp/models/operate_result.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_tool_results.dart';

// The diagnostic tools' results, read from the router's answer to their
// Operate. Only the diagnostics services call these: nothing above them sees
// an [OperateResult] (constitution Section 5.4.5, #2170), nor the TR-181
// statuses below, which are read here into the models' flags (#2189).

/// TR-181's `Status` of a diagnostic that ran to the end.
const _complete = 'Complete';

/// `NSLookupDiagnostics()`'s overall status on firmware that reports it the
/// way an answer's is; it also means the lookup ran to the end.
const _success = 'Success';

/// `IPPing()`'s status when the host name did not resolve.
const _cannotResolveHostName = 'Error_CannotResolveHostName';

/// A ping's result from the router's answer to `IPPing()`.
PingResult pingResultOf(OperateResult result, String host) {
  final args = result.outputArgs;
  return PingResult(
    host: host,
    successCount: int.tryParse(args['SuccessCount'] ?? '') ?? 0,
    failureCount: int.tryParse(args['FailureCount'] ?? '') ?? 0,
    avgResponseTime: int.tryParse(args['AverageResponseTime'] ?? '') ?? 0,
    minResponseTime: int.tryParse(args['MinimumResponseTime'] ?? '') ?? 0,
    maxResponseTime: int.tryParse(args['MaximumResponseTime'] ?? '') ?? 0,
    status: result.status,
    isComplete: result.status == _complete,
    hostNameUnresolved: result.status == _cannotResolveHostName,
  );
}

/// An NSLookup's result from the router's answer to `NSLookupDiagnostics()`.
///
/// The answer's output args typically include:
/// - Status: "Success", "Error_DNSServerNotResolved", "Error_HostNameNotResolved", etc.
/// - SuccessCount: number of successful results
/// - Result.{i}.Status, Result.{i}.HostNameReturned, Result.{i}.IPAddresses,
///   Result.{i}.DNSServerIP, Result.{i}.ResponseTime, Result.{i}.AnswerType
NsLookupResult nsLookupResultOf(OperateResult result, String hostName) {
  final args = result.outputArgs;

  final answerMap = <int, Map<String, String>>{};
  for (final entry in args.entries) {
    final match = RegExp(r'Result\.(\d+)\.(\w+)').firstMatch(entry.key);
    if (match != null) {
      final idx = int.parse(match.group(1)!);
      final field = match.group(2)!;
      answerMap.putIfAbsent(idx, () => {});
      answerMap[idx]![field] = entry.value;
    }
  }

  final answers = answerMap.entries.map((e) {
    final f = e.value;
    return NsLookupAnswer(
      index: e.key,
      status: f['Status'] ?? '',
      succeeded: f['Status'] == _success,
      answerType: f['AnswerType'] ?? '',
      hostNameReturned: f['HostNameReturned'] ?? '',
      ipAddresses: (f['IPAddresses'] ?? '')
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(),
      dnsServerIp: f['DNSServerIP'] ?? '',
      responseTimeMs: int.tryParse(f['ResponseTime'] ?? '') ?? 0,
    );
  }).toList()
    ..sort((a, b) => a.index.compareTo(b.index));

  final status = args['Status'] ?? result.status;
  return NsLookupResult(
    hostName: hostName,
    status: status,
    successCount: int.tryParse(args['SuccessCount'] ?? '') ?? 0,
    answers: answers,
    isComplete: status == _complete || status == _success,
  );
}

/// A traceroute's result from the router's answer to `TraceRoute()`.
TracerouteResult tracerouteResultOf(OperateResult result, String host) {
  final args = result.outputArgs;

  // Parse RouteHops.{i}.Host, RouteHops.{i}.HostAddress, RouteHops.{i}.RTTimes
  final hopMap = <int, Map<String, String>>{};
  for (final entry in args.entries) {
    final match = RegExp(r'RouteHops\.(\d+)\.(\w+)').firstMatch(entry.key);
    if (match != null) {
      final hopNum = int.parse(match.group(1)!);
      final field = match.group(2)!;
      hopMap.putIfAbsent(hopNum, () => {});
      hopMap[hopNum]![field] = entry.value;
    }
  }

  final hops = hopMap.entries.map((e) {
    final fields = e.value;
    final rtTimesStr = fields['RTTimes'] ?? '';
    final rtTimes = rtTimesStr.isNotEmpty
        ? rtTimesStr.split(',').map((s) => int.tryParse(s.trim()) ?? 0).toList()
        : <int>[];
    return TracerouteHop(
      hopNumber: e.key,
      host: fields['Host'] ?? '',
      hostAddress: fields['HostAddress'] ?? '',
      rtTimes: rtTimes,
    );
  }).toList()
    ..sort((a, b) => a.hopNumber.compareTo(b.hopNumber));

  return TracerouteResult(
    host: host,
    status: result.status,
    hops: hops,
    isComplete: result.status == _complete,
  );
}
