import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_tool_results.dart';

/// Which diagnostic tool is active.
enum DiagnosticType { ping, traceroute, nsLookup }

/// Lifecycle of a diagnostic run.
enum DiagnosticStatus { idle, running, completed, error }

/// State for the Network Diagnostics page.
///
/// Unlike most USP pages, this does NOT fetch on build — the user must
/// explicitly trigger a diagnostic run. The notifier starts in [idle] state.
class NetworkDiagnosticsState extends Equatable {
  final DiagnosticType activeTab;
  final DiagnosticStatus status;
  final String host;
  final int pingCount;
  final int maxHops;
  final String dnsServer;
  final PingResult? pingResult;
  final TracerouteResult? tracerouteResult;
  final NsLookupResult? nsLookupResult;
  final ServiceError? error;

  const NetworkDiagnosticsState({
    this.activeTab = DiagnosticType.ping,
    this.status = DiagnosticStatus.idle,
    this.host = '',
    this.pingCount = 3,
    this.maxHops = 30,
    this.dnsServer = '',
    this.pingResult,
    this.tracerouteResult,
    this.nsLookupResult,
    this.error,
  });

  NetworkDiagnosticsState copyWith({
    DiagnosticType? activeTab,
    DiagnosticStatus? status,
    String? host,
    int? pingCount,
    int? maxHops,
    String? dnsServer,
    PingResult? pingResult,
    bool clearPingResult = false,
    TracerouteResult? tracerouteResult,
    bool clearTracerouteResult = false,
    NsLookupResult? nsLookupResult,
    bool clearNsLookupResult = false,
    ServiceError? error,
    bool clearError = false,
  }) {
    return NetworkDiagnosticsState(
      activeTab: activeTab ?? this.activeTab,
      status: status ?? this.status,
      host: host ?? this.host,
      pingCount: pingCount ?? this.pingCount,
      maxHops: maxHops ?? this.maxHops,
      dnsServer: dnsServer ?? this.dnsServer,
      pingResult: clearPingResult ? null : (pingResult ?? this.pingResult),
      tracerouteResult: clearTracerouteResult
          ? null
          : (tracerouteResult ?? this.tracerouteResult),
      nsLookupResult:
          clearNsLookupResult ? null : (nsLookupResult ?? this.nsLookupResult),
      error: clearError ? null : (error ?? this.error),
    );
  }

  bool get isRunning => status == DiagnosticStatus.running;
  bool get hasResult =>
      status == DiagnosticStatus.completed &&
      (pingResult != null ||
          tracerouteResult != null ||
          nsLookupResult != null);

  @override
  List<Object?> get props => [
        activeTab,
        status,
        host,
        pingCount,
        maxHops,
        dnsServer,
        pingResult,
        tracerouteResult,
        nsLookupResult,
        error,
      ];
}
