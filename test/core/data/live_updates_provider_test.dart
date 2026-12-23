import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/live_updates_provider.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/services/sse_connection_manager.dart';
import 'package:privacy_gui/core/usp/services/sse_manager.dart';

class _MockSseManager extends Mock implements SseManager {}

class _MockConnection extends Mock implements SseConnectionManager {}

/// `liveUpdatesChannelProvider` replaced the banner's, the session chip's and
/// the LAN/WAN saves' own reads of `sseManagerProvider` (#2167 1c and 1e). It
/// must be null exactly when the manager is, and each member must do what
/// those callers did with the manager.
void main() {
  late _MockSseManager manager;
  late _MockConnection connection;

  setUp(() {
    manager = _MockSseManager();
    connection = _MockConnection();
    when(() => manager.connection).thenReturn(connection);
    when(() => connection.lastDisconnectCause)
        .thenReturn(LiveUpdatesDisconnectCause.deviceOffline);
    when(() => manager.tryReconnect()).thenAnswer((_) async => true);
    when(() => manager.disconnect()).thenAnswer((_) async {});
  });

  LiveUpdatesChannel? channelWith(SseManager? m) {
    final container = ProviderContainer(
      overrides: [sseManagerProvider.overrideWith((ref) => m)],
    );
    addTearDown(container.dispose);
    return container.read(liveUpdatesChannelProvider);
  }

  test('is null when there is no SSE manager (demo build, no session)', () {
    expect(channelWith(null), isNull);
  });

  test("lastDisconnectCause is the connection's, read at call time", () {
    final channel = channelWith(manager)!;

    expect(
        channel.lastDisconnectCause, LiveUpdatesDisconnectCause.deviceOffline);

    when(() => connection.lastDisconnectCause)
        .thenReturn(LiveUpdatesDisconnectCause.none);
    expect(channel.lastDisconnectCause, LiveUpdatesDisconnectCause.none);
  });

  test("tryReconnect is the manager's, with its answer", () async {
    expect(await channelWith(manager)!.tryReconnect(), isTrue);
    verify(() => manager.tryReconnect()).called(1);
  });

  test("disconnect is the manager's", () async {
    await channelWith(manager)!.disconnect();
    verify(() => manager.disconnect()).called(1);
  });
}
