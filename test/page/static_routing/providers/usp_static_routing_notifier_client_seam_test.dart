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

class _MockUspClient extends Mock implements UspClient {}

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
    when(() => usp.get(any())).thenAnswer((inv) async {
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
}
