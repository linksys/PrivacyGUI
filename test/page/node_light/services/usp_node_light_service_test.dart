import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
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
}
