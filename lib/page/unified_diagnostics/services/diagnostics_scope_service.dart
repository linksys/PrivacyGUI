import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/models/operate_result.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/services/network_diagnostics_executor.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_tool_results.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/diagnostic_session.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/diagnostic_tool_result_readers.dart';

/// Provider for [DiagnosticsScopeService].
///
/// Returns null if the [NetworkDiagnosticsExecutor] is not available.
final diagnosticsScopeServiceProvider = Provider<DiagnosticsScopeService?>(
  (ref) {
    final executor = ref.watch(networkDiagnosticsExecutorProvider);
    if (executor == null) return null;
    return DiagnosticsScopeService(executor);
  },
);

/// Service layer wrapper for [NetworkDiagnosticsExecutor] scope operations.
///
/// This service handles error mapping for scope acquisition and diagnostic
/// operations, ensuring that providers only receive [ServiceError] types
/// (per Article XIII of the constitution).
///
/// The manual tools open a [DiagnosticSession] and run their commands in it,
/// and get each command's result as a page model:
/// ```dart
/// final svc = ref.read(diagnosticsScopeServiceProvider);
/// final session = await svc!.openSession();
/// final result = await svc.runPing(session, host: '8.8.8.8');
/// // ...
/// await session.release();
/// ```
///
/// The speed test still holds the USP scope and reads the Operate's answer
/// itself, through [acquireScope], [ping] and [downloadDiagnostic]. Those go
/// with it: #2160 removes the speed test.
class DiagnosticsScopeService {
  final NetworkDiagnosticsExecutor _executor;

  DiagnosticsScopeService(this._executor);

  /// Opens a session for the manual tools' commands.
  ///
  /// Throws [ServiceError] on failure (not raw exceptions).
  Future<DiagnosticSession> openSession() async =>
      DiagnosticSession(await acquireScope());

  /// Pings [host] in [session], and reads the router's answer.
  ///
  /// Throws [ServiceError] on failure.
  Future<PingResult> runPing(
    DiagnosticSession session, {
    required String host,
    int numberOfRepetitions = 3,
    Duration timeout = const Duration(seconds: 30),
  }) async =>
      pingResultOf(
        await ping(
          session.scope,
          host: host,
          numberOfRepetitions: numberOfRepetitions,
          timeout: timeout,
        ),
        host,
      );

  /// Traces the route to [host] in [session], and reads the router's answer.
  ///
  /// Throws [ServiceError] on failure.
  Future<TracerouteResult> runTraceroute(
    DiagnosticSession session, {
    required String host,
    int? maxHopCount,
    Duration timeout = const Duration(seconds: 120),
  }) async =>
      tracerouteResultOf(
        await traceRoute(
          session.scope,
          host: host,
          maxHopCount: maxHopCount,
          timeout: timeout,
        ),
        host,
      );

  /// Looks [hostName] up in [session], and reads the router's answer.
  ///
  /// Throws [ServiceError] on failure.
  Future<NsLookupResult> runNsLookup(
    DiagnosticSession session, {
    required String hostName,
    String? dnsServer,
    Duration timeout = const Duration(seconds: 30),
  }) async =>
      nsLookupResultOf(
        await nsLookup(
          session.scope,
          hostName: hostName,
          dnsServer: dnsServer,
          timeout: timeout,
        ),
        hostName,
      );

  /// Acquires a diagnostic scope with error handling.
  ///
  /// Throws [ServiceError] on failure (not raw exceptions).
  Future<DiagnosticScope> acquireScope() async {
    try {
      return await _executor.acquireScope();
    } catch (e) {
      if (e is ServiceError) rethrow;
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Releases the given scope. Safe to call even if already released.
  Future<void> releaseScope(DiagnosticScope scope) async {
    if (scope.isReleased) return;
    try {
      await scope.release();
    } catch (e) {
      // Swallow release errors — scope cleanup is best-effort.
    }
  }

  /// Ping a host using the given scope.
  ///
  /// Throws [ServiceError] on failure.
  Future<OperateResult> ping(
    DiagnosticScope scope, {
    required String host,
    int numberOfRepetitions = 3,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    try {
      return await scope.ping(
        host: host,
        numberOfRepetitions: numberOfRepetitions,
        timeout: timeout,
      );
    } catch (e) {
      if (e is ServiceError) rethrow;
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Run traceroute using the given scope.
  ///
  /// Throws [ServiceError] on failure.
  Future<OperateResult> traceRoute(
    DiagnosticScope scope, {
    required String host,
    int? maxHopCount,
    Duration timeout = const Duration(seconds: 120),
  }) async {
    try {
      return await scope.traceRoute(
        host: host,
        maxHopCount: maxHopCount,
        timeout: timeout,
      );
    } catch (e) {
      if (e is ServiceError) rethrow;
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Run NS lookup using the given scope.
  ///
  /// Throws [ServiceError] on failure.
  Future<OperateResult> nsLookup(
    DiagnosticScope scope, {
    required String hostName,
    String? dnsServer,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    try {
      return await scope.nsLookup(
        hostName: hostName,
        dnsServer: dnsServer,
        timeout: timeout,
      );
    } catch (e) {
      if (e is ServiceError) rethrow;
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Run download diagnostic using the given scope.
  ///
  /// Throws [ServiceError] on failure.
  Future<OperateResult> downloadDiagnostic(
    DiagnosticScope scope, {
    required String downloadUrl,
    Duration timeout = const Duration(seconds: 120),
  }) async {
    try {
      return await scope.downloadDiagnostic(
        downloadUrl: downloadUrl,
        timeout: timeout,
      );
    } catch (e) {
      if (e is ServiceError) rethrow;
      throw mapUspErrorToServiceError(e);
    }
  }
}
