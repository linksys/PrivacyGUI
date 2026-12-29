import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/services/mac_filter_service.dart';

class MockUspClient extends Mock implements UspClient {}

const _modePath = 'Device.WiFi.DataElements.Network.X_LINKSYS_MACFilterMode';
const _listPath = 'Device.WiFi.DataElements.Network.X_LINKSYS_MACFilterList';
const _cmdPath = 'Device.WiFi.DataElements.Network.X_LINKSYS_SetMACFilter()';

void main() {
  late MockUspClient usp;
  late UspMacFilterService service;

  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
    registerFallbackValue(<List<Map<String, String>>>[]);
  });

  setUp(() {
    usp = MockUspClient();
    service = UspMacFilterService(usp);
  });

  void stubOperateOk() {
    when(() => usp.operate(any(), args: any(named: 'args')))
        .thenAnswer((_) async => {
              'success': true,
              'result': {
                'data': {'commandKey': 'k'}
              }
            });
  }

  // ---------------------------------------------------------------------------
  // fetchAll — the online devices the pages offer
  //
  // The MAC filter applies to Wi-Fi only (fronthaul BSSes, linksys/FWDEV#194): a
  // wired client is never blocked or admitted by it. So only wireless clients are
  // offered — Instant Privacy's pre-fill and both pages' Add picker. Host shapes
  // below are as the bench returns them: Wi-Fi via `Device.WiFi.Radio.N` and
  // `InterfaceType: Wi-Fi`; every wired client via `Device.Ethernet.Interface.1`.
  // ---------------------------------------------------------------------------

  group('fetchAll', () {
    Map<String, dynamic> host(int i, String mac,
            {required String layer1, String? type, String active = '1'}) =>
        {
          'Device.Hosts.Host.$i.PhysAddress': mac,
          'Device.Hosts.Host.$i.IPAddress': '192.168.1.${100 + i}',
          'Device.Hosts.Host.$i.HostName': 'host$i',
          'Device.Hosts.Host.$i.Active': active,
          'Device.Hosts.Host.$i.Layer1Interface': layer1,
          if (type != null) 'Device.Hosts.Host.$i.InterfaceType': type,
        };

    // The DataElements node IDs `fetchAll` reads to exclude the nodes' own
    // Hosts rows (#1688). Shaped as the bench reports them on
    // 2.0.3.26101482: lower-case colon form.
    Map<String, dynamic> nodes(List<String> ids) => {
          for (var i = 0; i < ids.length; i++)
            'Device.WiFi.DataElements.Network.Device.${i + 1}.ID': ids[i],
        };

    void stubHosts(
      Map<String, dynamic> hosts, {
      Map<String, dynamic> dataElements = const {},
      bool dataElementsFails = false,
    }) {
      when(() => usp.get(any())).thenAnswer((inv) async {
        final paths = inv.positionalArguments.first as List<String>;
        if (paths.first.startsWith('Device.Hosts.')) return hosts;
        if (paths.first
            .startsWith('Device.WiFi.DataElements.Network.Device.')) {
          if (dataElementsFails) throw 'USP get failed: 7026 Invalid path';
          return dataElements;
        }
        return {_modePath: 'Disabled', _listPath: ''};
      });
    }

    test('offers online wireless clients only, never wired ones', () async {
      stubHosts({
        ...host(1, 'ee:52:09:f8:2e:95',
            layer1: 'Device.WiFi.Radio.2', type: 'Wi-Fi'),
        ...host(2, 'aa:bb:cc:00:00:02',
            layer1: 'Device.Ethernet.Interface.1', type: 'Ethernet'),
        // No InterfaceType at all: Layer1Interface alone decides.
        ...host(3, 'aa:bb:cc:00:00:03', layer1: 'Device.Ethernet.Interface.1'),
        ...host(4, 'aa:bb:cc:00:00:04', layer1: 'Device.WiFi.Radio.1'),
      });

      final result = await service.fetchAll();

      expect(result.connectedDevices.map((d) => d.mac),
          ['EE:52:09:F8:2E:95', 'AA:BB:CC:00:00:04']);
    });

    // #1838: a Hosts IPAddress of 0.0.0.0 is no address, here as on every
    // other page; the picker then shows the device without a subtitle.
    test('a client reporting 0.0.0.0 is offered with no address', () async {
      stubHosts({
        ...host(1, 'ee:52:09:f8:2e:95',
            layer1: 'Device.WiFi.Radio.2', type: 'Wi-Fi'),
        'Device.Hosts.Host.1.IPAddress': '0.0.0.0',
        ...host(2, 'aa:bb:cc:00:00:04', layer1: 'Device.WiFi.Radio.1'),
      });

      final result = await service.fetchAll();

      expect(result.connectedDevices.map((d) => (d.mac, d.ipAddress)), [
        ('EE:52:09:F8:2E:95', ''),
        ('AA:BB:CC:00:00:04', '192.168.1.102'),
      ]);
    });

    test('an offline Wi-Fi client is not offered', () async {
      stubHosts({
        ...host(1, 'ce:dc:79:1d:0c:ab', layer1: '', type: 'Wi-Fi', active: '0'),
      });

      final result = await service.fetchAll();

      expect(result.connectedDevices, isEmpty);
    });

    // #1688 item 3 / PRODUCT_MANAGEMENT#124 REQ-10a. A mesh node offered here
    // could be denied, or left off an Allow list, and locked out of its own
    // network. FL-WRT 2.0 has no DeviceRole, so a node's Hosts row is
    // recognised only by its PhysAddress being a DataElements node ID.
    test('a mesh node is not offered, even as an online Wi-Fi host', () async {
      stubHosts(
        {
          // The agent's own Hosts row, which on 2.0 looks like any Wi-Fi host.
          ...host(1, 'aa:bb:cc:dd:ee:02',
              layer1: 'Device.WiFi.Radio.1', type: 'Wi-Fi'),
          ...host(2, 'dc:52:85:5d:d0:7c',
              layer1: 'Device.WiFi.Radio.2', type: 'Wi-Fi'),
        },
        dataElements: nodes(['74:12:13:21:56:3a', 'aa:bb:cc:dd:ee:02']),
      );

      final result = await service.fetchAll();

      expect(result.connectedDevices.map((d) => d.mac), ['DC:52:85:5D:D0:7C']);
    });

    // #1839. While an agent rejoins, its backhaul station has an online Wi-Fi
    // Hosts row. It is a node's own interface, so it is not offered either.
    test("a node's backhaul station is not offered", () async {
      const bss = 'Device.WiFi.DataElements.Network.Device.1.Radio.1.BSS.2.';
      stubHosts(
        {
          ...host(1, 'aa:bb:cc:dd:ee:0d',
              layer1: 'Device.WiFi.Radio.1', type: 'Wi-Fi'),
          ...host(2, '11:22:33:44:55:01',
              layer1: 'Device.WiFi.Radio.2', type: 'Wi-Fi'),
        },
        dataElements: {
          ...nodes(['aa:bb:cc:dd:ee:01']),
          '${bss}BSSID': 'aa:bb:cc:dd:ee:f2',
          '${bss}SSID': 'BackhaulSsid',
          '${bss}BackhaulUse': 'true',
          '${bss}FronthaulUse': 'false',
          '${bss}STA.1.MACAddress': 'aa:bb:cc:dd:ee:0d',
        },
      );

      final result = await service.fetchAll();

      expect(result.connectedDevices.map((d) => d.mac), ['11:22:33:44:55:01']);
    });

    // The node list only narrows the picker. A router without DataElements, or
    // a fault reading it, must leave the MAC filter page usable.
    test('a DataElements fault still returns the clients, excluding no node',
        () async {
      stubHosts(
        {
          ...host(1, 'dc:52:85:5d:d0:7c',
              layer1: 'Device.WiFi.Radio.2', type: 'Wi-Fi'),
        },
        dataElementsFails: true,
      );

      final result = await service.fetchAll();

      expect(result.connectedDevices.map((d) => d.mac), ['DC:52:85:5D:D0:7C']);
    });
  });

  // ---------------------------------------------------------------------------
  // setMacFilter — write side (validate, JSON-encode, operate)
  // ---------------------------------------------------------------------------

  group('setMacFilter', () {
    test('sends Mode and a JSON-array MACAddressList (not comma)', () async {
      stubOperateOk();

      await service.setMacFilter(
          MacFilterMode.deny, ['AA:BB:CC:DD:EE:01', 'AA:BB:CC:DD:EE:02']);

      final captured =
          verify(() => usp.operate(_cmdPath, args: captureAny(named: 'args')))
              .captured
              .single as Map;
      expect(captured['Mode'], 'Deny');
      expect(captured['MACAddressList'],
          jsonEncode(['AA:BB:CC:DD:EE:01', 'AA:BB:CC:DD:EE:02']));
    });

    test('normalizes and de-duplicates before sending', () async {
      stubOperateOk();

      await service.setMacFilter(MacFilterMode.deny,
          ['aa-bb-cc-dd-ee-01', 'AA:BB:CC:DD:EE:01', 'aa:bb:cc:dd:ee:02']);

      final captured =
          verify(() => usp.operate(_cmdPath, args: captureAny(named: 'args')))
              .captured
              .single as Map;
      expect(captured['MACAddressList'],
          jsonEncode(['AA:BB:CC:DD:EE:01', 'AA:BB:CC:DD:EE:02']));
    });

    test('Disabled omits the list entirely', () async {
      stubOperateOk();

      await service.setMacFilter(MacFilterMode.disabled, []);

      final captured =
          verify(() => usp.operate(_cmdPath, args: captureAny(named: 'args')))
              .captured
              .single as Map;
      expect(captured['Mode'], 'Disabled');
      expect(captured.containsKey('MACAddressList'), isFalse);
    });

    test('rejects a list over the 64 limit before sending', () async {
      stubOperateOk();
      final tooMany = List.generate(
          65,
          (i) =>
              '02:00:00:00:${(i ~/ 256).toRadixString(16).padLeft(2, '0')}:${(i % 256).toRadixString(16).padLeft(2, '0')}');

      expect(
        () => service.setMacFilter(MacFilterMode.deny, tooMany),
        throwsA(isA<InvalidInputError>()),
      );
      verifyNever(() => usp.operate(any(), args: any(named: 'args')));
    });

    test('exactly 64 is allowed', () async {
      stubOperateOk();
      final max = List.generate(
          64,
          (i) =>
              '02:00:00:00:${(i ~/ 256).toRadixString(16).padLeft(2, '0')}:${(i % 256).toRadixString(16).padLeft(2, '0')}');

      await service.setMacFilter(MacFilterMode.deny, max);

      verify(() => usp.operate(any(), args: any(named: 'args'))).called(1);
    });

    test('rejects a malformed MAC before sending', () async {
      stubOperateOk();

      expect(
        () => service.setMacFilter(MacFilterMode.deny, ['zz:zz:zz:zz:zz:zz']),
        throwsA(isA<InvalidInputError>()),
      );
      verifyNever(() => usp.operate(any(), args: any(named: 'args')));
    });

    // #1735: Instant Privacy can be turned on with no client online, so an
    // empty Allow list is sent, as an empty JSON array (not omitted).
    test('Allow with an empty list is sent as an empty array', () async {
      stubOperateOk();

      await service.setMacFilter(MacFilterMode.allow, []);

      final captured =
          verify(() => usp.operate(_cmdPath, args: captureAny(named: 'args')))
              .captured
              .single as Map;
      expect(captured['Mode'], 'Allow');
      expect(captured['MACAddressList'], jsonEncode(<String>[]));
    });

    test('de-dup counts toward the limit AFTER dedupe (65 dups of 1 → ok)',
        () async {
      stubOperateOk();

      await service.setMacFilter(
          MacFilterMode.deny, List.filled(65, 'AA:BB:CC:DD:EE:01'));

      final captured =
          verify(() => usp.operate(_cmdPath, args: captureAny(named: 'args')))
              .captured
              .single as Map;
      expect(captured['MACAddressList'], jsonEncode(['AA:BB:CC:DD:EE:01']));
    });

    test('maps a thrown operate error to ServiceError', () async {
      when(() => usp.operate(any(), args: any(named: 'args')))
          .thenThrow(const ConnectivityError(detail: 'down'));

      expect(
        () => service.setMacFilter(MacFilterMode.deny, ['AA:BB:CC:DD:EE:01']),
        throwsA(isA<ConnectivityError>()),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // #1636: Instant Privacy used to write `Device.WiFi.AccessPoint.*
  // .MACAddressControlEnabled` / `AllowedMACAddress`, which FLWRT 2.0 refuses on
  // an EasyMesh node. It now writes through this service, so the claim "it no
  // longer writes the AccessPoint path" is a claim about every call this service
  // makes to the client — asserted over a whole read-then-save round trip in the
  // mode Instant Privacy uses.
  // ---------------------------------------------------------------------------

  group('the AccessPoint write path is gone', () {
    test('an Allow round trip reads DataElements and writes only SetMACFilter',
        () async {
      final paths = <String>[];
      when(() => usp.get(any())).thenAnswer((inv) async {
        paths.addAll(inv.positionalArguments.first as List<String>);
        return {_modePath: 'Disabled', _listPath: ''};
      });
      stubOperateOk();

      await service.fetchAll();
      await service.setMacFilter(MacFilterMode.allow, ['AA:BB:CC:DD:EE:01']);

      expect(paths, isNot(contains(contains('AccessPoint'))));
      verify(() => usp.operate(_cmdPath, args: any(named: 'args'))).called(1);
      verifyNever(() => usp.set(any(),
          singleValue: any(named: 'singleValue'),
          allowPartial: any(named: 'allowPartial')));
      verifyNever(() =>
          usp.setOrdered(any(), allowPartial: any(named: 'allowPartial')));
    });
  });

  // ---------------------------------------------------------------------------
  // applyBlock — Block and Unblock from Live (#2180)
  //
  // It writes at once, so it reads the router's filter first and edits what it
  // reads: an edit made elsewhere since Live read the list is kept.
  // ---------------------------------------------------------------------------

  group('applyBlock', () {
    const phone = 'AA:BB:CC:DD:EE:01';
    const tablet = 'AA:BB:CC:DD:EE:02';

    void stubFilter(String mode, String list) {
      when(() => usp.get(any()))
          .thenAnswer((_) async => {_modePath: mode, _listPath: list});
    }

    Map sent() =>
        verify(() => usp.operate(_cmdPath, args: captureAny(named: 'args')))
            .captured
            .single as Map;

    test('edits the list the router holds now, not the one read before',
        () async {
      // The router lists the tablet, which Live has not seen.
      stubFilter('Deny', tablet);
      stubOperateOk();

      final after = await service.applyBlock(phone, MacFilterBlockAction.block);

      final args = sent();
      expect(args['Mode'], 'Deny');
      expect(args['MACAddressList'], jsonEncode([tablet, phone]));
      expect(after,
          const MacFilterData(mode: MacFilterMode.deny, macs: [tablet, phone]));
    });

    test('with the filter off, Block turns MAC Filtering on with that one',
        () async {
      stubFilter('Disabled', '');
      stubOperateOk();

      await service.applyBlock(phone, MacFilterBlockAction.block);

      final args = sent();
      expect(args['Mode'], 'Deny');
      expect(args['MACAddressList'], jsonEncode([phone]));
    });

    test('the last Unblock turns MAC Filtering off', () async {
      stubFilter('Deny', phone);
      stubOperateOk();

      final after =
          await service.applyBlock(phone, MacFilterBlockAction.unblock);

      final args = sent();
      expect(args['Mode'], 'Disabled');
      expect(args.containsKey('MACAddressList'), isFalse,
          reason: 'Disabled clears the list');
      expect(
          after, const MacFilterData(mode: MacFilterMode.disabled, macs: []));
    });

    test('in Instant Privacy, Block on the last allowed sends an empty list',
        () async {
      stubFilter('Allow', phone);
      stubOperateOk();

      await service.applyBlock(phone, MacFilterBlockAction.block);

      final args = sent();
      expect(args['Mode'], 'Allow');
      expect(args['MACAddressList'], jsonEncode(<String>[]));
    });

    test('an action the router already reflects writes nothing', () async {
      stubFilter('Deny', phone);

      final after = await service.applyBlock(phone, MacFilterBlockAction.block);

      verifyNever(() => usp.operate(any(), args: any(named: 'args')));
      expect(
          after, const MacFilterData(mode: MacFilterMode.deny, macs: [phone]));
    });

    test('a read that fails writes nothing, and says why', () async {
      when(() => usp.get(any()))
          .thenThrow('USP get failed: 7002 Internal error');

      await expectLater(service.applyBlock(phone, MacFilterBlockAction.block),
          throwsA(isA<ServiceError>()));
      verifyNever(() => usp.operate(any(), args: any(named: 'args')));
    });
  });

  // The protection popup's Instant Privacy switch writes at once, as Block
  // does, so it too edits the filter the router holds now (#2180, decision 5).
  group('applyInstantPrivacy', () {
    const phone = 'AA:BB:CC:DD:EE:01';
    const tablet = 'AA:BB:CC:DD:EE:02';

    void stubFilter(String mode, String list) {
      when(() => usp.get(any()))
          .thenAnswer((_) async => {_modePath: mode, _listPath: list});
    }

    Map sent() =>
        verify(() => usp.operate(_cmdPath, args: captureAny(named: 'args')))
            .captured
            .single as Map;

    test('on allows the Wi‑Fi devices online, over MAC Filtering', () async {
      stubFilter('Deny', tablet);
      stubOperateOk();

      final after = await service
          .applyInstantPrivacy(on: true, onlineWifiMacs: const [phone]);

      final args = sent();
      expect(args['Mode'], 'Allow');
      expect(args['MACAddressList'], jsonEncode([phone]));
      expect(
          after, const MacFilterData(mode: MacFilterMode.allow, macs: [phone]));
    });

    test('off, from Instant Privacy, turns the filter off', () async {
      stubFilter('Allow', phone);
      stubOperateOk();

      final after = await service
          .applyInstantPrivacy(on: false, onlineWifiMacs: const [phone]);

      expect(sent()['Mode'], 'Disabled');
      expect(
          after, const MacFilterData(mode: MacFilterMode.disabled, macs: []));
    });

    test('a switch the router already reflects writes nothing', () async {
      // Turned on elsewhere since Live read it: the router's list is kept.
      stubFilter('Allow', tablet);

      final after = await service
          .applyInstantPrivacy(on: true, onlineWifiMacs: const [phone]);

      verifyNever(() => usp.operate(any(), args: any(named: 'args')));
      expect(after,
          const MacFilterData(mode: MacFilterMode.allow, macs: [tablet]));
    });

    test('a read that fails writes nothing, and says why', () async {
      when(() => usp.get(any()))
          .thenThrow('USP get failed: 7002 Internal error');

      await expectLater(
          service.applyInstantPrivacy(on: true, onlineWifiMacs: const [phone]),
          throwsA(isA<ServiceError>()));
      verifyNever(() => usp.operate(any(), args: any(named: 'args')));
    });
  });
}
