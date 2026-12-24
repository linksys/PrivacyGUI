import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/static_routing/models/static_routing_ui_model.dart';
import 'package:privacy_gui/page/static_routing/providers/usp_static_routing_notifier.dart';
import 'package:privacy_gui/page/static_routing/services/usp_static_routing_service.dart';

import '../../../mocks/test_data/usp_refusal_test_data.dart';
import '../../../util/refusal_seam.dart';

class _MockUspClient extends Mock implements UspClient {}

/// Router reads so far: a re-read after a refused save shows here.
var _gets = 0;

const _router = 'Device.Routing.Router.4.';
const _lan = 'Device.IP.Interface.3';
const _wan = 'Device.IP.Interface.5';

/// The router's routing table: three static routes on `Router.4`, read by
/// the real service. The page edits them by their place in the list; which
/// router row each one is shows only in what the save writes.
Map<String, dynamic> _routing() {
  Map<String, dynamic> forwarding(
          int i, String alias, String dest, String iface, bool enable) =>
      {
        '${_router}IPv4Forwarding.$i.Enable': enable,
        '${_router}IPv4Forwarding.$i.DestIPAddress': dest,
        '${_router}IPv4Forwarding.$i.DestSubnetMask': '255.255.255.0',
        '${_router}IPv4Forwarding.$i.GatewayIPAddress': '192.168.1.254',
        '${_router}IPv4Forwarding.$i.Interface': iface,
        '${_router}IPv4Forwarding.$i.Origin': 'Static',
        '${_router}IPv4Forwarding.$i.ForwardingMetric': '0',
        '${_router}IPv4Forwarding.$i.Alias': alias,
      };
  return {
    '${_router}Alias': 'cpe-1',
    ...forwarding(5, 'Office', '10.5.0.0', _lan, true),
    ...forwarding(9, 'Lab', '10.9.0.0', _wan, true),
    ...forwarding(12, 'Old', '10.12.0.0', _wan, false),
  };
}

/// The static routing page's writes as the router receives them: the real
/// [UspStaticRoutingService] and notifier over a mocked [UspClient]. Every
/// Delete, Set and Add the client receives is recorded, in order, and that is
/// what is asserted — so retyping the routes' rows (#2168) cannot change
/// which rows a save writes without this failing. Run on the commit before
/// that retype and after it, unchanged.
void main() {
  late _MockUspClient usp;

  /// Every write the client receives, in order: `[method, argument]`.
  late List<List<Object?>> calls;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  Future<ProviderContainer> loaded() async {
    usp = _MockUspClient();
    calls = [];
    _gets = 0;
    when(() => usp.get(any())).thenAnswer((inv) async {
      _gets++;
      final paths = inv.positionalArguments.first as List<String>;
      if (paths.contains('Device.IP.Interface.*.Alias')) {
        return {'$_lan.Alias': 'lan', '$_wan.Alias': 'wan'};
      }
      return _routing();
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
            'instances': ['${_router}IPv4Forwarding.31.'],
          },
        },
      };
    });
    final c = ProviderContainer(overrides: [
      deviceCapabilitiesProvider
          .overrideWithValue(DeviceCapabilities(const {})),
      uspStaticRoutingServiceProvider
          .overrideWithValue(UspStaticRoutingService(usp)),
      mutationGateProvider.overrideWithValue(MutationGate()),
    ]);
    c.listen(uspStaticRoutingProvider, (_, __) {});
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(
        c.read(uspStaticRoutingProvider).settings.current.routes, hasLength(3));
    return c;
  }

  List<StaticRouteUIModel> routes(ProviderContainer c) =>
      c.read(uspStaticRoutingProvider).settings.current.routes;

  int indexOf(ProviderContainer c, String name) =>
      routes(c).indexWhere((r) => r.name == name);

  const added = StaticRouteUIModel(
    enabled: true,
    name: 'New',
    destIpAddress: '10.31.0.0',
    destSubnetMask: '255.255.0.0',
    gatewayIpAddress: '192.168.1.1',
    interfaceName: 'LAN',
  );

  test(
      'a save deletes, sets and adds each route by its own row, in that '
      'order', () async {
    final c = await loaded();
    final n = c.read(uspStaticRoutingProvider.notifier);

    n.editRoute(
        indexOf(c, 'Office'),
        routes(c)[indexOf(c, 'Office')]
            .copyWith(name: 'Office-2', gatewayIpAddress: '192.168.1.2'));
    n.toggleRoute(indexOf(c, 'Lab'), false);
    n.deleteRoute(indexOf(c, 'Old'));
    n.addRoute(added);
    await n.save();

    expect(calls, [
      [
        'delete',
        ['${_router}IPv4Forwarding.12.'],
      ],
      [
        'set',
        {
          '${_router}IPv4Forwarding.5.Alias': 'Office-2',
          '${_router}IPv4Forwarding.5.DestIPAddress': '10.5.0.0',
          '${_router}IPv4Forwarding.5.DestSubnetMask': '255.255.255.0',
          '${_router}IPv4Forwarding.5.Enable': true,
          '${_router}IPv4Forwarding.5.GatewayIPAddress': '192.168.1.2',
          '${_router}IPv4Forwarding.5.Interface': _lan,
          '${_router}IPv4Forwarding.9.Alias': 'Lab',
          '${_router}IPv4Forwarding.9.DestIPAddress': '10.9.0.0',
          '${_router}IPv4Forwarding.9.DestSubnetMask': '255.255.255.0',
          '${_router}IPv4Forwarding.9.Enable': false,
          '${_router}IPv4Forwarding.9.GatewayIPAddress': '192.168.1.254',
          '${_router}IPv4Forwarding.9.Interface': _wan,
        },
      ],
      [
        'add',
        [
          {
            'path': '${_router}IPv4Forwarding.',
            'params': {
              'Enable': true,
              'DestIPAddress': '10.31.0.0',
              'DestSubnetMask': '255.255.0.0',
              'GatewayIPAddress': '192.168.1.1',
              'Interface': _lan,
              'Alias': 'New',
            },
          },
        ],
      ],
    ]);
    c.dispose();
  });

  test(
      'a route renamed to a name another route keeps is refused before '
      'anything is written', () async {
    final c = await loaded();
    final n = c.read(uspStaticRoutingProvider.notifier);

    n.editRoute(indexOf(c, 'Office'),
        routes(c)[indexOf(c, 'Office')].copyWith(name: 'Lab'));

    await expectLater(
        n.save(),
        throwsA(isA<InvalidInputError>().having(
            (e) => e.field, 'field', StaticRoutingErrorKeys.duplicateName)));
    expect(calls, isEmpty);
    c.dispose();
  });

  test('two routes swapping names is refused, and nothing is written',
      () async {
    final c = await loaded();
    final n = c.read(uspStaticRoutingProvider.notifier);

    final office = indexOf(c, 'Office');
    final lab = indexOf(c, 'Lab');
    n.editRoute(office, routes(c)[office].copyWith(name: 'Lab'));
    n.editRoute(lab, routes(c)[lab].copyWith(name: 'Office'));

    await expectLater(
        n.save(),
        throwsA(isA<InvalidInputError>().having(
            (e) => e.field, 'field', StaticRoutingErrorKeys.duplicateName)));
    expect(calls, isEmpty);
    c.dispose();
  });

  test('a route may take the name of one the same save deletes', () async {
    final c = await loaded();
    final n = c.read(uspStaticRoutingProvider.notifier);

    n.deleteRoute(indexOf(c, 'Old'));
    final office = indexOf(c, 'Office');
    n.editRoute(office, routes(c)[office].copyWith(name: 'Old'));
    await n.save();

    expect(calls, [
      [
        'delete',
        ['${_router}IPv4Forwarding.12.'],
      ],
      [
        'set',
        {
          '${_router}IPv4Forwarding.5.Alias': 'Old',
          '${_router}IPv4Forwarding.5.DestIPAddress': '10.5.0.0',
          '${_router}IPv4Forwarding.5.DestSubnetMask': '255.255.255.0',
          '${_router}IPv4Forwarding.5.Enable': true,
          '${_router}IPv4Forwarding.5.GatewayIPAddress': '192.168.1.254',
          '${_router}IPv4Forwarding.5.Interface': _lan,
        },
      ],
    ]);
    c.dispose();
  });

  // #2169: what a refused save shows, logs and re-reads. Written before the
  // USP failure types are replaced, and it needs no edit after.
  group('a save the router refuses', () {
    Future<(ProviderContainer, UspStaticRoutingNotifier)> edited(
        WidgetTester tester, Map<String, dynamic> answer,
        {bool alsoDelete = false}) async {
      late ProviderContainer c;
      await tester.runAsync(() async => c = await loaded());
      final n = c.read(uspStaticRoutingProvider.notifier);
      answerSets(usp, answer);
      final office = indexOf(c, 'Office');
      n.editRoute(
          office, routes(c)[office].copyWith(gatewayIpAddress: '192.168.1.9'));
      if (alsoDelete) n.deleteRoute(indexOf(c, 'Old'));
      _gets = 0;
      return (c, n);
    }

    testWidgets('a refusal the router names is shown as that field',
        (tester) async {
      final (c, n) = await edited(
          tester,
          refusedSetEnvelope(
            instancePath: '${_router}IPv4Forwarding.5.',
            refusedLeaf: 'GatewayIPAddress',
            message: 'ErrorInvalidGateway: 192.168.1.9 is not reachable.',
            otherLeaves: ['Enable', 'Alias'],
          ));

      final seen = await refusalOf(tester, n.save);
      final reads = _gets;

      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            'Invalid input: ErrorInvalidGateway: ErrorInvalidGateway: 192.168.1.9 is not reachable.',
      ));

      expect(reads, 3, reason: 'router reads after the refused save');
      c.dispose();
    });

    testWidgets('a refusal with a code alone is shown by the code',
        (tester) async {
      final (c, n) = await edited(
          tester,
          setRefused('${_router}IPv4Forwarding.5.GatewayIPAddress',
              code: 7004, message: 'Invalid value'));

      final seen = await refusalOf(tester, n.save);
      final reads = _gets;

      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged: '[StaticRouting] batch: Invalid value',
      ));

      expect(reads, 3, reason: 'router reads after the refused save');
      c.dispose();
    });

    testWidgets('a delete that lands and an edit that is refused',
        (tester) async {
      final (c, n) = await edited(
          tester,
          setRefused('${_router}IPv4Forwarding.5.GatewayIPAddress',
              code: 7004, message: 'Invalid value'),
          alsoDelete: true);

      final seen = await refusalOf(tester, n.save);
      final reads = _gets;

      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged: '(Partial) [StaticRouting] batch: Invalid value',
      ));

      expect(reads, 3, reason: 'router reads after the refused save');
      c.dispose();
    });
  });
}
