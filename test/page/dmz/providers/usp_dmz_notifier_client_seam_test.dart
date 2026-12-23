import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/dmz/providers/usp_dmz_notifier.dart';
import 'package:privacy_gui/page/local_network/providers/lan_data_provider.dart';

import '../../../mocks/provider_overrides/mock_dashboard_cards.dart';
import '../../../mocks/test_data/local_network_test_data.dart';

class _MockUspClient extends Mock implements UspClient {}

/// Saving an edited DMZ entry, from the notifier down to the transport: the
/// row the edit is written to.
///
/// The notifier's own tests mock the service, so a change in how the entry is
/// identified between notifier and service (#2168) would rewrite their
/// verifications. This runs the real service against a mocked UspClient
/// and asserts only on what UspClient is asked to set. Written before that
/// change, and it needs no edit after it.
void main() {
  late _MockUspClient usp;
  late ProviderContainer container;

  setUp(() {
    usp = _MockUspClient();
    when(() => usp.get(any())).thenAnswer((_) async => {
          'Device.Firewall.DMZ.3.Enable': true,
          'Device.Firewall.DMZ.3.DestIP': '192.168.1.50',
          'Device.Firewall.DMZ.3.SourcePrefix': '0.0.0.0/0',
          'Device.Firewall.DMZ.3.Interface': '',
          'Device.Firewall.DMZ.3.Description': 'DMZ',
          'Device.Firewall.DMZ.3.Status': 'Enabled',
        });
    when(() => usp.set(any())).thenAnswer((_) async => {
          'success': true,
          'result': {'data': <String, dynamic>{}},
        });
    container = ProviderContainer(overrides: [
      uspClientProvider.overrideWith((ref) => usp),
      mutationGateProvider.overrideWithValue(MutationGate()),
      lanDataProvider.overrideWith(
          () => FixedLanDataNotifier(LocalNetworkTestData.createLanData())),
    ]);
    container.listen(uspDmzProvider, (_, __) {});
    addTearDown(container.dispose);
  });

  test('an edit of the existing entry is written to that entry', () async {
    container.read(uspDmzProvider);
    await pumpEventQueue();
    final notifier = container.read(uspDmzProvider.notifier);

    notifier.updateSetting((m) => m.copyWith(destIp: '192.168.1.200'));
    await notifier.save();

    final sets = verify(() => usp.set(captureAny())).captured;
    final written = <String, dynamic>{
      for (final s in sets) ...(s as Map<String, dynamic>),
    };
    expect(written, isNotEmpty);
    expect(written.keys, everyElement(startsWith('Device.Firewall.DMZ.3.')));
    expect(written['Device.Firewall.DMZ.3.DestIP'], '192.168.1.200');
    verifyNever(() => usp.add(any()));
    verifyNever(() => usp.delete(any()));
  });
}
