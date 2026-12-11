import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';

import '../../../mocks/test_data/node_light_test_data.dart';
import '../../../mocks/test_data/usp_envelope_test_data.dart';

class MockUspClient extends Mock implements UspClient {}

class MockBridgeRequestThrottler extends Mock
    implements BridgeRequestThrottler {}

void main() {
  const led = NodeLightTestData.ledTable;
  const controller = NodeLightTestData.controllerMac;
  const agent = NodeLightTestData.agentMac;
  const secondAgent = NodeLightTestData.secondAgentMac;
  const agentDe = NodeLightTestData.agentDataElements;
  const secondAgentDe = NodeLightTestData.secondAgentDataElements;

  late MockUspClient usp;
  late UspNodeLightService service;

  setUp(() {
    usp = MockUspClient();
    service = UspNodeLightService(usp);
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer((_) async => NodeLightTestData.setApplied);
  });

  void answer(Map<String, dynamic> rows) =>
      when(() => usp.get(any())).thenAnswer((_) async => rows);

  group('fetch', () {
    test('reads the whole table in one Get', () async {
      answer(NodeLightTestData.rows());

      await service.fetch();

      final paths =
          verify(() => usp.get(captureAny())).captured.single as List<String>;
      expect(paths, containsAll(['$led*.Alias', '$led*.Name', '$led*.Enable']));
    });

    test('lands each Identified_LED row on its node by AL-MAC', () async {
      // Controller on DataElements 1, agents on 4 and 6; LED rows 1..4, the
      // controller's night mode row second, so the agents are LED.3 and LED.4.
      answer(NodeLightTestData.rows());

      final model = await service.fetch();

      expect(model.identifyLights, [
        NodeLightTestData.identifyKey(controller, 1),
        NodeLightTestData.identifyKey(agent, agentDe),
        NodeLightTestData.identifyKey(secondAgent, secondAgentDe),
      ]);
      expect(model.canBlink(NodeLightTestData.target(agent, agentDe)), isTrue);
      expect(
          model.canBlink(NodeLightTestData.target(secondAgent, secondAgentDe)),
          isTrue);
    });

    test('matches an Alias MAC in lower case', () async {
      answer(NodeLightTestData.rows(macCase: (mac) => mac.toLowerCase()));

      final model = await service.fetch();

      expect(model.canBlink(NodeLightTestData.target(agent, agentDe)), isTrue);
    });

    test('a node without a row cannot blink', () async {
      answer(NodeLightTestData.rows(nodes: const [
        (mac: controller, dataElements: 1, controller: true),
        (mac: agent, dataElements: agentDe, controller: false),
      ]));

      final model = await service.fetch();

      expect(
          model.canBlink(NodeLightTestData.target(secondAgent, secondAgentDe)),
          isFalse);
    });

    test('finds the night mode row and reads its schedule in order', () async {
      answer(NodeLightTestData.rows(nightModeEnabled: true));

      final model = await service.fetch();

      expect(
          model.nightMode,
          const NightModeLightUIModel(enabled: true, ranges: [
            NightModeRangeUIModel(isDark: true, durationMs: 8 * 3600000),
            NightModeRangeUIModel(isDark: false, durationMs: 12 * 3600000),
            NightModeRangeUIModel(isDark: true, durationMs: 4 * 3600000),
          ]));
    });

    test('a router without a night mode row has none', () async {
      answer(NodeLightTestData.rows(nodes: const [
        (mac: controller, dataElements: 1, controller: false),
      ]));

      final model = await service.fetch();

      expect(model.nightMode, isNull);
      expect(model.isSupported, isTrue);
    });

    test('skips a row that names no node light', () async {
      answer({
        ...NodeLightTestData.rows(),
        ...NodeLightTestData.identifyRow(9, alias: 'cpe-power', name: 'Power'),
      });

      final model = await service.fetch();

      expect(model.identifyLights, hasLength(3));
    });

    test('an empty table is a router without Device.LEDs', () async {
      // Each path answers 7026 there, and the client leaves it out
      answer(const {});

      expect(await service.fetch(), const NodeLightsUIModel.unsupported());
    });

    test('a Get refused as not found is also unsupported', () async {
      when(() => usp.get(any()))
          .thenThrow('Get failed: Protocol error: Invalid path (code: 7026)');

      expect(await service.fetch(), const NodeLightsUIModel.unsupported());
    });

    test('any other failure throws a ServiceError', () async {
      when(() => usp.get(any())).thenThrow(
          'Get failed: Transport error: HTTP error: HTTP 503 (code: 9999)');

      await expectLater(service.fetch(), throwsA(isA<ServiceError>()));
    });

    test('a row missing a required leaf throws, not unsupported', () async {
      answer(NodeLightTestData.rows()..remove('${led}3.Alias'));

      await expectLater(service.fetch(), throwsA(isA<ServiceError>()));
    });

    group('fresh', () {
      late MockBridgeRequestThrottler throttler;

      setUp(() {
        throttler = MockBridgeRequestThrottler();
        when(() => usp.throttler).thenReturn(throttler);
        answer(NodeLightTestData.rows());
      });

      test('drops the throttler cache before it reads', () async {
        await service.fetch(fresh: true);

        verifyInOrder([() => throttler.clearCache(), () => usp.get(any())]);
      });

      test('keeps the cache otherwise', () async {
        await service.fetch();

        verifyNever(() => throttler.clearCache());
      });
    });
  });

  group('setBlink', () {
    test('reads the table fresh, then sets Enable on the node\'s row',
        () async {
      final throttler = MockBridgeRequestThrottler();
      when(() => usp.throttler).thenReturn(throttler);
      answer(NodeLightTestData.rows());

      await service.setBlink(NodeLightTestData.target(agent, agentDe),
          on: true);

      verifyInOrder([
        () => throttler.clearCache(),
        () => usp.get(any()),
        // LED.3: the controller has 1 and 2
        () => usp.set({'${led}3.Enable': true}),
      ]);
    });

    test('stops with Enable false', () async {
      answer(NodeLightTestData.rows());

      await service.setBlink(NodeLightTestData.target(controller, 1),
          on: false);

      verify(() => usp.set({'${led}1.Enable': false})).called(1);
    });

    test('goes to the row whose Alias matches after the table renumbered',
        () async {
      // The page read the second agent at LED.4; the first agent then left,
      // so it is LED.3, and its DataElements instance is unchanged.
      answer(NodeLightTestData.rows(nodes: const [
        (mac: controller, dataElements: 1, controller: true),
        (mac: secondAgent, dataElements: secondAgentDe, controller: false),
      ]));

      await service.setBlink(
          NodeLightTestData.target(secondAgent, secondAgentDe),
          on: true);

      verify(() => usp.set({'${led}3.Enable': true})).called(1);
    });

    test('a node no longer listed is not found and nothing is written',
        () async {
      answer(NodeLightTestData.rows(nodes: const [
        (mac: controller, dataElements: 1, controller: true),
      ]));

      await expectLater(
        service.setBlink(NodeLightTestData.target(agent, agentDe), on: true),
        throwsA(isA<ResourceNotFoundError>()),
      );
      verifyNever(
          () => usp.set(any(), allowPartial: any(named: 'allowPartial')));
    });

    test('never writes the night mode row', () async {
      // The controller's AL-MAC is on both of its rows
      answer(NodeLightTestData.rows());

      await service.setBlink(NodeLightTestData.target(controller, 1), on: true);

      verify(() => usp.set({'${led}1.Enable': true})).called(1);
      verifyNever(() => usp.set({'${led}2.Enable': true}));
    });

    test('a 9007 refusal throws with the code', () async {
      answer(NodeLightTestData.rows());
      when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer(
        (_) async => UspEnvelopeTestData.parameterErrors(
          {'${led}3.Enable': (code: 9007, message: 'Invalid value')},
          success: false,
        ),
      );

      await expectLater(
        service.setBlink(NodeLightTestData.target(agent, agentDe), on: true),
        throwsA(isA<UspCompleteFailureError>()
            .having((e) => e.failures.single.errorCode, 'errorCode', 9007)),
      );
    });

    test('a write the router never answered maps to a ServiceError', () async {
      answer(NodeLightTestData.rows());
      when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenThrow(UspEnvelopeTestData.unansweredWrite('Set'));

      await expectLater(
        service.setBlink(NodeLightTestData.target(agent, agentDe), on: true),
        throwsA(isA<NetworkError>()),
      );
    });

    test('a failed re-read throws and nothing is written', () async {
      when(() => usp.get(any())).thenThrow(
          'Get failed: Transport error: HTTP error: HTTP 503 (code: 9999)');

      await expectLater(
        service.setBlink(NodeLightTestData.target(agent, agentDe), on: true),
        throwsA(isA<ServiceError>()),
      );
      verifyNever(
          () => usp.set(any(), allowPartial: any(named: 'allowPartial')));
    });
  });

  group('saveNightMode', () {
    // The controller's night_mode_LED is LED.2 in the default mesh
    const night = '${led}2.';
    const ce = '${night}CycleElement.';
    const h = 3600000;

    /// Every Set sent, in order.
    late List<Map<String, dynamic>> sets;

    void stored({
      bool enabled = false,
      List<({bool dark, int hours})> schedule =
          NodeLightTestData.defaultSchedule,
    }) =>
        answer(NodeLightTestData.rows(
            nightModeEnabled: enabled, schedule: schedule));

    setUp(() {
      sets = [];
      when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((i) async {
        sets.add(Map.of(i.positionalArguments.first as Map<String, dynamic>));
        return NodeLightTestData.setApplied;
      });
    });

    /// The ranges Set for [ranges], in CycleElement order.
    Map<String, dynamic> rangesSet(List<({bool dark, int hours})> ranges) => {
          for (final (i, r) in ranges.indexed) ...{
            '$ce${i + 1}.Color': r.dark ? '000000' : 'FFFFFF',
            '$ce${i + 1}.Duration': r.hours * h,
          },
        };

    /// Fails the Set whose keys include [key] with 9007, as ledsmngr refuses.
    void refuse(String key) {
      when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((i) async {
        final params = i.positionalArguments.first as Map<String, dynamic>;
        sets.add(Map.of(params));
        if (!params.containsKey(key)) return NodeLightTestData.setApplied;
        return UspEnvelopeTestData.parameterErrors(
          {key: (code: 9007, message: 'Invalid value')},
          success: false,
        );
      });
    }

    const scheduled = NightModeSetting.scheduled(NightModeWindow(1, 6));

    group('the one-Set paths', () {
      test('On while night mode is on is Enable=false only', () async {
        stored(enabled: true);

        await service.saveNightMode(const NightModeSetting.on());

        expect(sets, [
          {'${night}Enable': false},
        ]);
      });

      test('the stored 20 to 8, switched on, is Enable=true only', () async {
        stored();

        await service.saveNightMode(
            const NightModeSetting.scheduled(NightModeWindow(20, 8)));

        expect(sets, [
          {'${night}Enable': true},
        ]);
      });

      test('Off that the stored ranges already hold is Enable=true only',
          () async {
        stored(schedule: const [
          (dark: true, hours: 8),
          (dark: true, hours: 12),
          (dark: true, hours: 4),
        ]);

        await service.saveNightMode(const NightModeSetting.off());

        expect(sets, [
          {'${night}Enable': true},
        ]);
      });
    });

    group('nothing to write', () {
      test('On while night mode is already off', () async {
        stored();

        await service.saveNightMode(const NightModeSetting.on());

        expect(sets, isEmpty);
      });

      test('the window night mode already keeps', () async {
        stored(enabled: true);

        await service.saveNightMode(
            const NightModeSetting.scheduled(NightModeWindow(20, 8)));

        expect(sets, isEmpty);
      });
    });

    group('the three-Set path', () {
      test('disables, writes every range, then enables, each its own Set',
          () async {
        stored(enabled: true);

        await service.saveNightMode(scheduled);

        expect(sets, [
          {'${night}Enable': false},
          rangesSet(const [
            (dark: false, hours: 1),
            (dark: true, hours: 5),
            (dark: false, hours: 18),
          ]),
          {'${night}Enable': true},
        ]);
      });

      test('skips the disable when night mode is already off', () async {
        stored();

        await service.saveNightMode(scheduled);

        expect(sets, [
          rangesSet(const [
            (dark: false, hours: 1),
            (dark: true, hours: 5),
            (dark: false, hours: 18),
          ]),
          {'${night}Enable': true},
        ]);
      });

      test('Off from the default schedule darkens every range', () async {
        stored();

        await service.saveNightMode(const NightModeSetting.off());

        expect(
            sets.first.entries.where((e) => e.key.endsWith('Color')),
            everyElement(predicate<MapEntry<String, dynamic>>(
                (e) => e.value == '000000')));
        expect(sets.last, {'${night}Enable': true});
      });

      test('a window starting at midnight', () async {
        stored();

        await service.saveNightMode(
            const NightModeSetting.scheduled(NightModeWindow(0, 6)));

        expect(
            sets.first,
            rangesSet(const [
              (dark: true, hours: 6),
              (dark: false, hours: 9),
              (dark: false, hours: 9),
            ]));
      });

      test('a window ending at midnight', () async {
        stored();

        await service.saveNightMode(
            const NightModeSetting.scheduled(NightModeWindow(22, 0)));

        expect(
            sets.first,
            rangesSet(const [
              (dark: false, hours: 11),
              (dark: false, hours: 11),
              (dark: true, hours: 2),
            ]));
      });

      test('more than three stored ranges are all written', () async {
        stored(schedule: const [
          (dark: true, hours: 6),
          (dark: true, hours: 2),
          (dark: false, hours: 12),
          (dark: true, hours: 4),
        ]);

        await service.saveNightMode(scheduled);

        final ranges = sets.first;
        expect(ranges.keys.where((k) => k.endsWith('Duration')), hasLength(4));
        final total = ranges.entries
            .where((e) => e.key.endsWith('Duration'))
            .fold<int>(0, (sum, e) => sum + (e.value as int));
        expect(total, 24 * h);
      });
    });

    group('nothing written', () {
      test('a window the stored ranges are too few to express', () async {
        stored(schedule: const [
          (dark: true, hours: 8),
          (dark: false, hours: 16),
        ]);

        await expectLater(service.saveNightMode(scheduled),
            throwsA(isA<InvalidInputError>()));
        expect(sets, isEmpty);
      });

      test('an unrepresentable target', () async {
        stored();

        await expectLater(
            service.saveNightMode(const NightModeSetting.unrepresentable()),
            throwsA(isA<InvalidInputError>()));
        expect(sets, isEmpty);
      });

      test('a router without a night mode row', () async {
        answer(NodeLightTestData.rows(nodes: const [
          (
            mac: NodeLightTestData.controllerMac,
            dataElements: 1,
            controller: false
          ),
        ]));

        await expectLater(service.saveNightMode(scheduled),
            throwsA(isA<ResourceNotFoundError>()));
        expect(sets, isEmpty);
      });
    });

    group('a failure part-way', () {
      test('at the disable, nothing was applied', () async {
        stored(enabled: true);
        refuse('${night}Enable');

        await expectLater(service.saveNightMode(scheduled),
            throwsA(isA<UspCompleteFailureError>()));
        expect(sets, hasLength(1));
      });

      test('at the ranges after the disable, it was applied in part', () async {
        stored(enabled: true);
        refuse('${ce}1.Color');

        await expectLater(
          service.saveNightMode(scheduled),
          throwsA(isA<SavePartlyAppliedError>()
              .having((e) => e.cause, 'cause', isA<UspCompleteFailureError>())),
        );
        expect(sets, hasLength(2));
      });

      test('at the ranges with no disable before them, nothing was applied',
          () async {
        stored();
        refuse('${ce}1.Color');

        await expectLater(service.saveNightMode(scheduled),
            throwsA(isA<UspCompleteFailureError>()));
        expect(sets, hasLength(1));
      });

      test('at the enable, it was applied in part', () async {
        stored();
        when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
            .thenAnswer((i) async {
          final params = i.positionalArguments.first as Map<String, dynamic>;
          sets.add(Map.of(params));
          return params.containsKey('${night}Enable')
              ? UspEnvelopeTestData.parameterErrors(
                  {'${night}Enable': (code: 9007, message: 'Invalid value')},
                  success: false)
              : NodeLightTestData.setApplied;
        });

        await expectLater(service.saveNightMode(scheduled),
            throwsA(isA<SavePartlyAppliedError>()));
        expect(sets, hasLength(2));
      });
    });

    test('reads and writes the ranges in Order, not in instance order',
        () async {
      // Order runs opposite to the CycleElement instances: CycleElement.3 is
      // the first range (dark 8 h), CycleElement.1 the last (dark 4 h)
      final rows = NodeLightTestData.rows(nightModeEnabled: true)
        ..['${ce}1.Order'] = '3'
        ..['${ce}1.Color'] = '000000'
        ..['${ce}1.Duration'] = '${4 * h}'
        ..['${ce}3.Order'] = '1'
        ..['${ce}3.Color'] = '000000'
        ..['${ce}3.Duration'] = '${8 * h}';
      answer(rows);

      final read = await service.fetch();
      expect(NightModeSetting.of(read.nightMode!),
          const NightModeSetting.scheduled(NightModeWindow(20, 8)));

      await service.saveNightMode(scheduled);

      // 1 -> 6: lit 1 h first, so on CycleElement.3, Order 1
      expect(sets[1], {
        '${ce}3.Color': 'FFFFFF',
        '${ce}3.Duration': 1 * h,
        '${ce}2.Color': '000000',
        '${ce}2.Duration': 5 * h,
        '${ce}1.Color': 'FFFFFF',
        '${ce}1.Duration': 18 * h,
      });
    });

    test('writes the night mode row the fresh read names', () async {
      // An agent listed first moves the controller's rows to LED.2 and LED.3
      final throttler = MockBridgeRequestThrottler();
      when(() => usp.throttler).thenReturn(throttler);
      answer(NodeLightTestData.rows(nodes: const [
        (mac: NodeLightTestData.agentMac, dataElements: 3, controller: false),
        (
          mac: NodeLightTestData.controllerMac,
          dataElements: 1,
          controller: true
        ),
      ], nightModeEnabled: true));

      await service.saveNightMode(const NightModeSetting.on());

      verifyInOrder([() => throttler.clearCache(), () => usp.get(any())]);
      expect(sets, [
        {'${led}3.Enable': false},
      ]);
    });
  });
}
