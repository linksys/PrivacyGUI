import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/manual_tools_state.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/diagnostic_session.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/diagnostics_scope_service.dart';

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final manualToolsProvider = AsyncNotifierProvider.autoDispose<
    ManualToolsNotifier, NetworkDiagnosticsState>(
  ManualToolsNotifier.new,
);

// ---------------------------------------------------------------------------
// Notifier
// ---------------------------------------------------------------------------

class ManualToolsNotifier
    extends AutoDisposeAsyncNotifier<NetworkDiagnosticsState> {
  DiagnosticSession? _session;

  @override
  Future<NetworkDiagnosticsState> build() async {
    ref.onDispose(() async {
      final session = _session;
      _session = null;
      if (session != null) {
        try {
          await session.release();
        } catch (e) {
          logger
              .w('[USP][Diagnostics]: Failed to release scope on dispose: $e');
        }
      }
    });
    // No initial fetch — user triggers diagnostics explicitly.
    return const NetworkDiagnosticsState();
  }

  DiagnosticsScopeService get _svc {
    final svc = ref.read(diagnosticsScopeServiceProvider);
    if (svc == null) {
      throw const ConnectivityError(
          detail: 'DiagnosticsScopeService not available');
    }
    return svc;
  }

  Future<DiagnosticSession> _ensureSession() async {
    final existing = _session;
    if (existing != null && !existing.isReleased) return existing;

    final session = await _svc.openSession();
    _session = session;
    return session;
  }

  // -------------------------------------------------------------------------
  // UI state mutations (synchronous)
  // -------------------------------------------------------------------------

  void updateHost(String host) {
    final s = state.valueOrNull;
    if (s == null) return;
    state = AsyncData(s.copyWith(host: host, clearError: true));
  }

  void updatePingCount(int count) {
    final s = state.valueOrNull;
    if (s == null) return;
    state = AsyncData(s.copyWith(pingCount: count));
  }

  void updateMaxHops(int hops) {
    final s = state.valueOrNull;
    if (s == null) return;
    state = AsyncData(s.copyWith(maxHops: hops));
  }

  void updateDnsServer(String server) {
    final s = state.valueOrNull;
    if (s == null) return;
    state = AsyncData(s.copyWith(dnsServer: server, clearError: true));
  }

  void switchTab(DiagnosticType tab) {
    final s = state.valueOrNull;
    if (s == null) return;
    state = AsyncData(s.copyWith(activeTab: tab, clearError: true));
  }

  // -------------------------------------------------------------------------
  // Ping
  // -------------------------------------------------------------------------

  Future<void> runPing() async {
    final s = state.valueOrNull;
    if (s == null || s.isRunning || s.host.isEmpty) return;

    state = AsyncData(s.copyWith(
      status: DiagnosticStatus.running,
      clearPingResult: true,
      clearError: true,
    ));

    try {
      final session = await _ensureSession();
      final pingResult = await _svc.runPing(
        session,
        host: s.host,
        numberOfRepetitions: s.pingCount,
        timeout: const Duration(seconds: 30),
      );

      logger.d('[USP][Diagnostics]: Ping complete — '
          'avg=${pingResult.avgResponseTime}ms, '
          '${pingResult.successCount}/${pingResult.totalCount} success');

      state = AsyncData(state.requireValue.copyWith(
        status: DiagnosticStatus.completed,
        pingResult: pingResult,
      ));
    } on ServiceError catch (e) {
      logger.w('[USP][Diagnostics]: Ping failed: $e');
      state = AsyncData(state.requireValue.copyWith(
        status: DiagnosticStatus.error,
        error: e,
      ));
    }
  }

  // -------------------------------------------------------------------------
  // Traceroute
  // -------------------------------------------------------------------------

  Future<void> runTraceroute() async {
    final s = state.valueOrNull;
    if (s == null || s.isRunning || s.host.isEmpty) return;

    state = AsyncData(s.copyWith(
      status: DiagnosticStatus.running,
      clearTracerouteResult: true,
      clearError: true,
    ));

    try {
      final session = await _ensureSession();
      final traceResult = await _svc.runTraceroute(
        session,
        host: s.host,
        maxHopCount: s.maxHops,
        timeout: const Duration(seconds: 120),
      );

      logger.d('[USP][Diagnostics]: Traceroute complete — '
          '${traceResult.hops.length} hops');

      state = AsyncData(state.requireValue.copyWith(
        status: DiagnosticStatus.completed,
        tracerouteResult: traceResult,
      ));
    } on ServiceError catch (e) {
      logger.w('[USP][Diagnostics]: Traceroute failed: $e');
      state = AsyncData(state.requireValue.copyWith(
        status: DiagnosticStatus.error,
        error: e,
      ));
    }
  }

  // -------------------------------------------------------------------------
  // NS Lookup
  // -------------------------------------------------------------------------

  Future<void> runNsLookup() async {
    final s = state.valueOrNull;
    if (s == null || s.isRunning || s.host.isEmpty) return;

    state = AsyncData(s.copyWith(
      status: DiagnosticStatus.running,
      clearNsLookupResult: true,
      clearError: true,
    ));

    try {
      final session = await _ensureSession();
      final dnsServer = s.dnsServer.trim();
      final lookupResult = await _svc.runNsLookup(
        session,
        hostName: s.host,
        dnsServer: dnsServer.isEmpty ? null : dnsServer,
        timeout: const Duration(seconds: 30),
      );

      logger.d('[USP][Diagnostics]: NS Lookup complete — '
          'status=${lookupResult.status}, '
          '${lookupResult.answers.length} answers');

      state = AsyncData(state.requireValue.copyWith(
        status: DiagnosticStatus.completed,
        nsLookupResult: lookupResult,
      ));
    } on ServiceError catch (e) {
      logger.w('[USP][Diagnostics]: NS Lookup failed: $e');
      state = AsyncData(state.requireValue.copyWith(
        status: DiagnosticStatus.error,
        error: e,
      ));
    }
  }
}
