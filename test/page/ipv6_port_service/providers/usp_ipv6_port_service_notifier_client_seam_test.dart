import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/ipv6_port_service/models/ipv6_port_service_ui_model.dart';
import 'package:privacy_gui/page/ipv6_port_service/providers/usp_ipv6_port_service_notifier.dart';
import 'package:privacy_gui/page/ipv6_port_service/services/usp_ipv6_port_service_service.dart';

import '../../../mocks/test_data/usp_refusal_test_data.dart';
import '../../../util/refusal_seam.dart';

class _MockUspClient extends Mock implements UspClient {}

/// Router reads so far: a re-read after a refused save shows here.
var _gets = 0;

const _chain = 'Device.Firewall.Chain.3.';

/// The router's firewall: the UPnP chain, and the default chain with three
/// IPv6 port-service rules the page lists. Read by the real service. The page
/// edits rules by their place in the list; which router row each one is shows
/// only in what the save writes.
Map<String, dynamic> _firewall() {
  Map<String, dynamic> rule(int i, String description, String ip, int port,
          int protocol, bool enable) =>
      {
        '${_chain}Rule.$i.Enable': enable,
        '${_chain}Rule.$i.Description': description,
        '${_chain}Rule.$i.IPVersion': 6,
        '${_chain}Rule.$i.DestIP': ip,
        '${_chain}Rule.$i.DestPort': port,
        '${_chain}Rule.$i.DestPortRangeMax': port + 1,
        '${_chain}Rule.$i.Protocol': protocol,
        '${_chain}Rule.$i.Target': 'Accept',
        '${_chain}Rule.$i.CreationDate': '2026-01-15T12:00:00.000Z',
      };
  return {
    'Device.Firewall.Chain.2.Name': 'UPnP Port Mapping (dynamic rules)',
    '${_chain}Name': 'Defaults Configuration',
    ...rule(26, 'Game', '2001:db8::1', 3074, 6, true),
    ...rule(27, 'Cam', '2001:db8::2', 554, 17, true),
    ...rule(28, 'Old', '2001:db8::3', 8000, 255, false),
  };
}

/// The IPv6 port service page's writes as the router receives them: the real
/// [UspIpv6PortServiceService] and notifier over a mocked [UspClient]. Every
/// Delete, Set and Add the client receives is recorded, in order, and that is
/// what is asserted — so retyping the rules' rows (#2168) cannot change which
/// rows a save writes without this failing. Run on the commit before that
/// retype and after it, unchanged.
void main() {
  late _MockUspClient usp;

  /// Every write the client receives, in order: `[method, argument]`.
  late List<List<Object?>> calls;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  Future<ProviderContainer> loaded() async {
    usp = _MockUspClient();
    calls = [];
    _gets = 0;
    when(() => usp.get(any())).thenAnswer((_) async {
      _gets++;
      return _firewall();
    });
    when(() => usp.delete(any())).thenAnswer((inv) async {
      calls.add(['delete', inv.positionalArguments.first]);
      return {
        'success': true,
        'result': {'data': <String, dynamic>{}},
      };
    });
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer((inv) async {
      calls.add([
        'set',
        Map<String, dynamic>.from(
            inv.positionalArguments.first as Map<String, dynamic>),
      ]);
      return {
        'success': true,
        'result': {'data': <String, dynamic>{}},
      };
    });
    when(() => usp.add(any())).thenAnswer((inv) async {
      calls.add(['add', inv.positionalArguments.first]);
      return {
        'success': true,
        'result': {
          'data': {
            'affectedCount': 1,
            'instances': ['${_chain}Rule.31.'],
          },
        },
      };
    });
    final c = ProviderContainer(overrides: [
      uspIpv6PortServiceServiceProvider
          .overrideWithValue(UspIpv6PortServiceService(usp)),
      mutationGateProvider.overrideWithValue(MutationGate()),
    ]);
    c.listen(uspIpv6PortServiceProvider, (_, __) {});
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(c.read(uspIpv6PortServiceProvider).settings.current.rules,
        hasLength(3));
    return c;
  }

  List<Ipv6PortServiceRuleUIModel> rules(ProviderContainer c) =>
      c.read(uspIpv6PortServiceProvider).settings.current.rules;

  int indexOf(ProviderContainer c, String description) =>
      rules(c).indexWhere((r) => r.description == description);

  const added = Ipv6PortServiceRuleUIModel(
    enabled: true,
    description: 'New',
    ipv6Address: '2001:db8::9',
    protocol: 'TCP',
    startPort: 9000,
    endPort: 9001,
  );

  test('a save deletes, sets and adds each rule by its own row, in that order',
      () async {
    final c = await loaded();
    final n = c.read(uspIpv6PortServiceProvider.notifier);

    final game = indexOf(c, 'Game');
    n.editRule(
        game, rules(c)[game].copyWith(description: 'Game-2', startPort: 3075));
    n.toggleRule(indexOf(c, 'Cam'), false);
    n.deleteRule(indexOf(c, 'Old'));
    n.addRule(added);
    await n.save();

    expect(calls, [
      [
        'delete',
        ['${_chain}Rule.28.'],
      ],
      [
        'set',
        {
          '${_chain}Rule.26.Enable': true,
          '${_chain}Rule.26.Description': 'Game-2',
          '${_chain}Rule.26.DestIP': '2001:db8::1',
          '${_chain}Rule.26.DestPort': 3075,
          '${_chain}Rule.26.DestPortRangeMax': 3075,
          '${_chain}Rule.26.Protocol': 6,
          '${_chain}Rule.26.Target': 'Accept',
          '${_chain}Rule.27.Enable': false,
          '${_chain}Rule.27.Description': 'Cam',
          '${_chain}Rule.27.DestIP': '2001:db8::2',
          '${_chain}Rule.27.DestPort': 554,
          '${_chain}Rule.27.DestPortRangeMax': 555,
          '${_chain}Rule.27.Protocol': 17,
          '${_chain}Rule.27.Target': 'Accept',
        },
      ],
      [
        'add',
        [
          {
            'path': '${_chain}Rule.',
            'params': {
              'Enable': true,
              'Description': 'New',
              'IPVersion': 6,
              'DestIP': '2001:db8::9',
              'DestPort': 9000,
              'DestPortRangeMax': 9001,
              'Protocol': 6,
              'Target': 'Accept',
            },
          },
        ],
      ],
    ]);
    c.dispose();
  });

  test('a save that only turns a rule off sets that rule alone', () async {
    final c = await loaded();
    final n = c.read(uspIpv6PortServiceProvider.notifier);

    n.toggleRule(indexOf(c, 'Game'), false);
    await n.save();

    expect(calls, [
      [
        'set',
        {
          '${_chain}Rule.26.Enable': false,
          '${_chain}Rule.26.Description': 'Game',
          '${_chain}Rule.26.DestIP': '2001:db8::1',
          '${_chain}Rule.26.DestPort': 3074,
          '${_chain}Rule.26.DestPortRangeMax': 3075,
          '${_chain}Rule.26.Protocol': 6,
          '${_chain}Rule.26.Target': 'Accept',
        },
      ],
    ]);
    c.dispose();
  });

  // #2169: what a refused save shows, logs and re-reads. Written before the
  // USP failure types are replaced, and it needs no edit after.
  group('a save the router refuses', () {
    Map<String, dynamic> refusedEdit() => refusedSetEnvelope(
          instancePath: '${_chain}Rule.26.',
          refusedLeaf: 'DestPort',
          message: 'ErrorRulesOverlap: port 3075 is already opened.',
          otherLeaves: ['Enable', 'Description'],
        );

    testWidgets(
        'refused as a whole: the reason is shown, and the router is not read '
        'again', (tester) async {
      late ProviderContainer c;
      await tester.runAsync(() async => c = await loaded());
      final n = c.read(uspIpv6PortServiceProvider.notifier);
      answerSets(usp, refusedEdit());

      final game = indexOf(c, 'Game');
      n.editRule(game, rules(c)[game].copyWith(startPort: 3075));
      _gets = 0;
      final seen = await refusalOf(tester, n.save);
      final reads = _gets;

      expect(seen, (
        message:
            'The router did not accept this rule: its ports overlap another rule on the same protocol.',
        logged:
            '[IPv6PortService] batch: SetParameterGroup: group set failed at \'Device.Firewall.Chain.3.Rule.26.DestPort\' (Invalid value)',
      ));

      expect(reads, 1, reason: 'router reads after the refused save');
      c.dispose();
    });

    testWidgets(
        'a delete that lands and an edit that is refused: written in part, so '
        'the router is read again', (tester) async {
      late ProviderContainer c;
      await tester.runAsync(() async => c = await loaded());
      final n = c.read(uspIpv6PortServiceProvider.notifier);
      answerSets(usp, refusedEdit());

      final game = indexOf(c, 'Game');
      n.editRule(game, rules(c)[game].copyWith(startPort: 3075));
      n.deleteRule(indexOf(c, 'Old'));
      _gets = 0;
      final seen = await refusalOf(tester, n.save);
      final reads = _gets;

      expect(seen, (
        message:
            'The router did not accept this rule: its ports overlap another rule on the same protocol.',
        logged:
            '(Partial) [IPv6PortService] batch: SetParameterGroup: group set failed at \'Device.Firewall.Chain.3.Rule.26.DestPort\' (Invalid value)',
      ));

      expect(reads, 2, reason: 'router reads after the refused save');
      c.dispose();
    });
  });
}
