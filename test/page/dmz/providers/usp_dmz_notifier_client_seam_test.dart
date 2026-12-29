import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/dmz/models/dmz_ui_model.dart';
import 'package:privacy_gui/page/dmz/providers/usp_dmz_notifier.dart';
import 'package:privacy_gui/page/local_network/providers/lan_data_provider.dart';

import '../../../mocks/provider_overrides/mock_dashboard_cards.dart';
import '../../../mocks/test_data/local_network_test_data.dart';
import '../../../mocks/test_data/usp_refusal_test_data.dart';
import '../../../util/refusal_seam.dart';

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

  /// Router reads so far: a re-read after a refused save shows here.
  var gets = 0;

  setUp(() {
    usp = _MockUspClient();
    gets = 0;
    when(() => usp.get(any())).thenAnswer((_) async => {
          if (++gets > 0) 'Device.Firewall.DMZ.3.Enable': true,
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

  // #2169: what a refused save shows, logs and re-reads. Written before the
  // USP failure types are replaced, and it needs no edit after.
  group('a save the router refuses', () {
    const p = 'Device.Firewall.DMZ.3.';

    testWidgets(
        'refused as a whole: the reason is shown, and the router is not read '
        'again', (tester) async {
      container.read(uspDmzProvider);
      await tester.runAsync(pumpEventQueue);
      final notifier = container.read(uspDmzProvider.notifier);
      when(() => usp.set(any())).thenAnswer((_) async => refusedSetEnvelope(
            instancePath: p,
            refusedLeaf: 'DestIP',
            message: "ErrorInvalidDestinationIPAddress: '192.168.1.77'.",
            otherLeaves: ['Enable', 'SourcePrefix'],
          ));

      notifier.updateSetting((m) => m.copyWith(destIp: '192.168.1.77'));
      gets = 0;
      final seen = await refusalOf(tester, notifier.save);
      final reads = gets;

      expect(seen, (
        message: 'The router did not accept the DMZ host\'s IP address.',
        logged:
            'DMZ update failed: Device.Firewall.DMZ.3.Enable: SetParameterGroup: group set failed at \'Device.Firewall.DMZ.3.DestIP\' (Invalid value); Device.Firewall.DMZ.3.SourcePrefix: SetParameterGroup: group set failed at \'Device.Firewall.DMZ.3.DestIP\' (Invalid value); Device.Firewall.DMZ.3.DestIP: ErrorInvalidDestinationIPAddress: \'192.168.1.77\'.',
      ));

      expect(reads, 0, reason: 'router reads after the refused save');
    });

    testWidgets(
        'a refused switch from IP to MAC: written in part, so the router is '
        'read again', (tester) async {
      container.read(uspDmzProvider);
      await tester.runAsync(pumpEventQueue);
      final notifier = container.read(uspDmzProvider.notifier);
      when(() => usp.set(any())).thenAnswer((_) async => refusedSetEnvelope(
            instancePath: p,
            refusedLeaf: 'X_LINKSYS_DestMACAddress',
            message: "ErrorInvalidDestinationMACAddress: 'aa:bb:cc:dd:ee:01'.",
            otherLeaves: ['DestIP', 'Enable', 'SourcePrefix'],
          ));

      notifier.updateSetting((m) => m.copyWith(
          destinationType: DmzDestinationType.mac,
          destMac: 'aa:bb:cc:dd:ee:01'));
      gets = 0;
      final seen = await refusalOf(tester, notifier.save);
      final reads = gets;

      expect(seen, (
        message: 'The router did not accept the DMZ host\'s MAC address.',
        logged:
            '(Partial) DMZ switch from ip refused, the router may hold no host: DMZ update failed: Device.Firewall.DMZ.3.DestIP: SetParameterGroup: group set failed at \'Device.Firewall.DMZ.3.X_LINKSYS_DestMACAddress\' (Invalid value); Device.Firewall.DMZ.3.Enable: SetParameterGroup: group set failed at \'Device.Firewall.DMZ.3.X_LINKSYS_DestMACAddress\' (Invalid value); Device.Firewall.DMZ.3.SourcePrefix: SetParameterGroup: group set failed at \'Device.Firewall.DMZ.3.X_LINKSYS_DestMACAddress\' (Invalid value); Device.Firewall.DMZ.3.X_LINKSYS_DestMACAddress: ErrorInvalidDestinationMACAddress: \'aa:bb:cc:dd:ee:01\'.',
      ));

      expect(reads, 3, reason: 'router reads after the refused save');
    });
  });
}
