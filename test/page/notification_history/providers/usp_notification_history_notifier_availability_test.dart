import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/services/bridge_endpoints.dart';
import 'package:privacy_gui/framework/mode/bridge_config.dart';
import 'package:privacy_gui/page/notification_history/providers/usp_notification_history_notifier.dart';

/// `notificationHistoryAvailableProvider` is what the page renders its "not
/// available in this mode" state from: true exactly when the transport has
/// remote reads (a Guardian session). The view's own tests override the
/// provider, so nothing pinned how it is decided.
///
/// Pinned at the transport seam, `bridgeConfigProvider`. Written before #2167
/// 1e moved the decision behind the service, and unchanged on both sides of
/// that change.
void main() {
  const reads = RemoteReads(
    state: 's',
    notificationsHistory: 'h',
    notificationsBase: 'n',
    resultsBase: 'r',
  );

  bool availableWith(BridgeConfig? config) {
    final container = ProviderContainer(
      overrides: [bridgeConfigProvider.overrideWithValue(config)],
    );
    addTearDown(container.dispose);
    return container.read(notificationHistoryAvailableProvider);
  }

  test('available when the bridge has remote reads', () {
    expect(
      availableWith(const BridgeConfig(
          endpoints: BridgeEndpoints.local, remoteReads: reads)),
      isTrue,
    );
  });

  test('not available when the bridge has no remote reads (local)', () {
    expect(
      availableWith(const BridgeConfig(endpoints: BridgeEndpoints.local)),
      isFalse,
    );
  });

  test('not available with no bridge at all', () {
    expect(availableWith(null), isFalse);
  });
}
