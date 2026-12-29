import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/generated/subscriptions.g.dart' as generated;

/// Re-exports the auto-generated core SSE subscription list so that
/// non-service layers (e.g. orchestrators) don't import codegen directly.
const coreSubscriptions = generated.coreSubscriptions;

/// Core subscriptions whose path only exists on firmware with a capability.
///
/// `mac-filter-mode-valuechange` names an overlay leaf that firmware without
/// the MAC filter (#1635) does not serve. The router refuses that subscription,
/// and Remote Assistance counts a refused core subscription as a failure, so
/// every session there would end on the "partial" snackbar (#1755).
const _requiredCapability = {
  'mac-filter-mode-valuechange': DeviceCapability.wifiMacFilter,
};

/// The core subscriptions this router can serve: every row of
/// [coreSubscriptions] except those whose capability it lacks.
List<(String, String, String)> coreSubscriptionsFor(
        DeviceCapabilities capabilities) =>
    coreSubscriptions.where((row) {
      final needed = _requiredCapability[row.$1];
      return needed == null || capabilities.has(needed);
    }).toList();

/// Connects the push channel, unless it is connected already, and registers
/// the core subscriptions for the device's capabilities: the always-on ones
/// the dashboard depends on. Returns false, having done nothing, when there is
/// no push channel.
///
/// The dashboard calls this once its first reads have settled and the bridge
/// is idle, since subscription requests competing with those reads overload
/// the router's single-threaded USP agent (503s). Moved here from the
/// dashboard orchestrator (#2171), unchanged.
Future<bool> startCoreSubscriptions(Ref ref) async {
  final manager = ref.read(sseManagerProvider);
  if (manager == null) return false;

  // Ensure SSE is connected (normally via sseBootstrapProvider,
  // but explicitly check for post-reload scenarios).
  if (!manager.isConnected) {
    await manager.connect();
  }

  // Capabilities are resolved at login, before the dashboard opens.
  manager.setCoreSubscriptions(
      coreSubscriptionsFor(ref.read(deviceCapabilitiesProvider)));
  await manager.registerCoreSubscriptions();
  return true;
}
