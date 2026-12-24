import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/port_forwarding/providers/port_forwarding_data_provider.dart';
import 'package:privacy_gui/page/port_forwarding/providers/usp_port_forwarding_page_notifier.dart';

import '../../../mocks/test_data/usp_add_refusal_test_data.dart';
import '../../../mocks/test_data/usp_refusal_test_data.dart';
import '../../../util/refusal_seam.dart';

class _MockUspClient extends Mock implements UspClient {}

const _ok = {
  'success': true,
  'result': {'data': <String, dynamic>{}},
};

/// The port forwarding page's refused saves, from the notifier down to the
/// transport, and what each one shows, logs and re-reads (#2169).
///
/// The page saves its forwarding and its triggering rules as two batches, and
/// a save in which one batch wrote and the other was refused reads as written
/// in part; a save that wrote nothing keeps the user's edit. Written before
/// the USP failure types are replaced, and it needs no edit after.
void main() {
  late _MockUspClient usp;
  late ProviderContainer container;

  /// Router reads so far: a re-read after a refused save shows here.
  var gets = 0;

  Map<String, dynamic> mapping(int i, String description) => {
        'Device.NAT.PortMapping.$i.Enable': true,
        'Device.NAT.PortMapping.$i.ExternalPort': 80 + i,
        'Device.NAT.PortMapping.$i.ExternalPortEndRange': 80 + i,
        'Device.NAT.PortMapping.$i.InternalPort': 8080 + i,
        'Device.NAT.PortMapping.$i.InternalClient': '192.168.1.10$i',
        'Device.NAT.PortMapping.$i.Protocol': 'TCP',
        'Device.NAT.PortMapping.$i.Description': description,
      };

  Map<String, dynamic> trigger(int i, String description) => {
        'Device.NAT.PortTrigger.$i.Enable': true,
        'Device.NAT.PortTrigger.$i.Description': description,
        'Device.NAT.PortTrigger.$i.Port': 20 + i,
        'Device.NAT.PortTrigger.$i.PortEndRange': 20 + i,
        'Device.NAT.PortTrigger.$i.Protocol': 'TCP',
      };

  /// The forwarding batch's Set is refused; the triggering batch's lands.
  void refuseForwardingSets() {
    Future<Map<String, dynamic>> answer(Invocation inv) async {
      final params = inv.positionalArguments.first as Map<String, dynamic>;
      if (params.keys.any((k) => k.startsWith('Device.NAT.PortMapping.'))) {
        return refusedSetEnvelope(
          instancePath: 'Device.NAT.PortMapping.2.',
          refusedLeaf: 'ExternalPort',
          message: 'ErrorRulesOverlap: external port 18080 is already '
              'forwarded.',
          otherLeaves: ['Enable', 'Description'],
        );
      }
      return _ok;
    }

    when(() => usp.set(any())).thenAnswer(answer);
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer(answer);
  }

  setUp(() {
    usp = _MockUspClient();
    gets = 0;
    when(() => usp.get(any())).thenAnswer((_) async {
      gets++;
      return {
        ...mapping(1, 'web'),
        ...mapping(2, 'game'),
        ...trigger(1, 'ftp'),
        ...trigger(2, 'irc'),
      };
    });
    answerSets(usp, _ok);
    container = ProviderContainer(overrides: [
      uspClientProvider.overrideWith((ref) => usp),
      mutationGateProvider.overrideWithValue(MutationGate()),
    ]);
    container.listen(uspPortForwardingPageProvider, (_, __) {});
    container.listen(portForwardingDataProvider, (_, __) {});
    addTearDown(container.dispose);
  });

  Future<UspPortForwardingPageNotifier> loaded(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      await container.read(portForwardingDataProvider.future);
    });
    final settings =
        container.read(uspPortForwardingPageProvider).settings.current;
    expect(settings.forwardingRules, hasLength(2));
    expect(settings.triggeringRules, hasLength(2));
    return container.read(uspPortForwardingPageProvider.notifier);
  }

  void editGame(UspPortForwardingPageNotifier n) {
    final game = container
        .read(uspPortForwardingPageProvider)
        .settings
        .current
        .forwardingRules
        .singleWhere((r) => r.description == 'game');
    n.editForwardingRule(game, game.copyWith(externalPort: 18080));
  }

  testWidgets(
      'a forwarding edit refused as a whole: the reason is shown, and the '
      'router is not read again', (tester) async {
    final n = await loaded(tester);
    refuseForwardingSets();

    editGame(n);
    gets = 0;
    final seen = await refusalOf(tester, n.save);
    final reads = gets;

    expect(seen, (
      message:
          'The router did not accept this rule: its ports overlap another rule on the same protocol.',
      logged:
          '[PortForwarding] batch: SetParameterGroup: group set failed at \'Device.NAT.PortMapping.2.ExternalPort\' (Invalid value)',
    ));

    expect(reads, 0, reason: 'router reads after the refused save');
  });

  testWidgets(
      'a refused forwarding edit and a triggering edit that lands: written in '
      'part, so the router is read again', (tester) async {
    final n = await loaded(tester);
    refuseForwardingSets();

    editGame(n);
    final irc = container
        .read(uspPortForwardingPageProvider)
        .settings
        .current
        .triggeringRules
        .singleWhere((r) => r.description == 'irc');
    n.toggleTriggeringRule(irc, false);
    gets = 0;
    final seen = await refusalOf(tester, n.save);
    final reads = gets;

    expect(seen, (
      message:
          'The router did not accept this rule: its ports overlap another rule on the same protocol.',
      logged:
          '(Partial) [PortForwarding] batch: SetParameterGroup: group set failed at \'Device.NAT.PortMapping.2.ExternalPort\' (Invalid value)',
    ));

    expect(reads, 4, reason: 'router reads after the refused save');
  });

  testWidgets('an add the router refuses as a whole', (tester) async {
    final n = await loaded(tester);
    when(() => usp.add(any())).thenAnswer((_) async =>
        UspAddRefusalTestData.refusedAsAWhole(
            table: 'Device.NAT.PortMapping.',
            refusedParam: 'ExternalPort',
            message: 'ErrorTooManyRules: at most 25 rules.'));

    gets = 0;
    final seen = await refusalOf(
        tester,
        () => n.immediateAddForwarding(
            externalPort: 9000,
            internalPort: 9000,
            internalClient: '192.168.1.120',
            protocol: 'TCP',
            description: 'new'));
    final reads = gets;

    expect(seen, (
      message: 'The router did not accept this rule: the list is full.',
      logged: 'Add forwarding failed: ErrorTooManyRules: at most 25 rules.',
    ));

    expect(reads, 0, reason: 'router reads after the refused save');
  });

  testWidgets(
      'an add whose refused row the router will not delete: the card re-reads',
      (tester) async {
    final n = await loaded(tester);
    when(() => usp.add(any()))
        .thenAnswer((_) async => UspAddRefusalTestData.refusedAdd(
              instances: ['Device.NAT.PortMapping.3.'],
              refusedRow: 'Device.NAT.PortMapping.3.',
              refusedParam: 'ExternalPort',
              message: 'ErrorRulesOverlap: external port 9000 is already '
                  'forwarded.',
            ));
    when(() => usp.delete(any())).thenThrow('Delete failed: Transport error');

    gets = 0;
    final seen = await refusalOf(
        tester,
        () => n.immediateAddForwarding(
            externalPort: 9000,
            internalPort: 9000,
            internalClient: '192.168.1.120',
            protocol: 'TCP',
            description: 'new'));
    final reads = gets;

    expect(seen, (
      message:
          'The router did not accept this rule: its ports overlap another rule on the same protocol.',
      logged:
          '(Partial) Add forwarding partial failure: SetParameterGroup: group set failed at \'Device.NAT.PortMapping.3.ExternalPort\' (Resources exceeded)',
    ));

    expect(reads, 1, reason: 'router reads after the refused save');
  });
}
