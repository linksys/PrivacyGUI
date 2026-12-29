import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_write_confirm_provider.dart';

class _MockUspClient extends Mock implements UspClient {}

class _MockThrottler extends Mock implements BridgeRequestThrottler {}

/// `dropWifiReadBackCache` makes a Wi-Fi read-back ask the router again rather
/// than the GET cache (#1212 second review). Nothing pinned it.
///
/// Pinned at the transport seam, a mocked `UspClient` and its throttler, so the
/// tests hold however the provider side reaches the cache. They were written
/// before #2167 1d moved that reach behind a session facade, and run unchanged
/// on both sides of it.
void main() {
  // A provider whose only job is to hand the test a Ref.
  final drop =
      Provider<void Function()>((ref) => () => dropWifiReadBackCache(ref));

  test("drops the session client's GET cache, once per call", () {
    final usp = _MockUspClient();
    final throttler = _MockThrottler();
    when(() => usp.throttler).thenReturn(throttler);
    final container = ProviderContainer(
      overrides: [uspClientProvider.overrideWith((ref) => usp)],
    );
    addTearDown(container.dispose);

    container.read(drop)();
    container.read(drop)();

    verify(() => throttler.clearCache()).called(2);
  });

  test('with no session it does nothing, and does not throw', () {
    final container = ProviderContainer(
      overrides: [uspClientProvider.overrideWith((ref) => null)],
    );
    addTearDown(container.dispose);

    expect(() => container.read(drop)(), returnsNormally);
  });

  test('a client with no throttler is not an error', () {
    final usp = _MockUspClient();
    when(() => usp.throttler).thenReturn(null);
    final container = ProviderContainer(
      overrides: [uspClientProvider.overrideWith((ref) => usp)],
    );
    addTearDown(container.dispose);

    expect(() => container.read(drop)(), returnsNormally);
  });
}
