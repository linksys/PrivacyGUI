import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/refusal_reason.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/generated/port_forwarding.g.dart';
import 'package:privacy_gui/generated/port_triggering.g.dart';
import 'package:privacy_gui/page/_shared/models/port_forwarding_rule_ui_model.dart';
import 'package:privacy_gui/page/port_forwarding/models/port_triggering_rule_ui_model.dart';
import 'package:privacy_gui/page/port_forwarding/services/usp_port_forwarding_service.dart';

import '../../../mocks/test_data/usp_refusal_test_data.dart';
import '../../../mocks/test_data/usp_add_refusal_test_data.dart';
import '../../../mocks/test_data/usp_envelope_test_data.dart';

class MockUspClient extends Mock implements UspClient {}

// ---------------------------------------------------------------------------
// WASM v0.11.0 response helpers
// ---------------------------------------------------------------------------

Map<String, dynamic> uspSuccess({Map<String, dynamic> data = const {}}) => {
      'success': true,
      'result': {'data': data},
    };

Map<String, dynamic> uspAddSuccess(List<String> instances) => {
      'success': true,
      'result': {
        'data': {
          'affectedCount': instances.length,
          'instances': instances,
        },
      },
    };

Map<String, dynamic> uspFailure(
        {String path = 'bulk_operation',
        int errorCode = 7004,
        String errorMessage = 'Operation failed'}) =>
    UspEnvelopeTestData.pathErrors(
      {path: (code: errorCode, message: errorMessage)},
      success: false,
    );

void main() {
  late MockUspClient mockUsp;
  late UspPortForwardingService service;

  setUpAll(() {
    registerFallbackValue(const PortForwarding(items: []));
    registerFallbackValue(const PortTriggering(items: []));
    registerFallbackValue(<Map<String, dynamic>>[]);
    registerFallbackValue(<String>[]);
  });

  setUp(() {
    mockUsp = MockUspClient();
    service = UspPortForwardingService(mockUsp);
  });

  // ---------------------------------------------------------------------------
  // fetch
  // ---------------------------------------------------------------------------

  group('UspPortForwardingService — fetchForwardingRules', () {
    test('fetches and transforms forwarding rules', () async {
      when(() => mockUsp.get(any())).thenAnswer((_) async => <String, dynamic>{
            'Device.NAT.PortMapping.1.Enable': true,
            'Device.NAT.PortMapping.1.ExternalPort': 80,
            'Device.NAT.PortMapping.1.ExternalPortEndRange': 80,
            'Device.NAT.PortMapping.1.InternalPort': 8080,
            'Device.NAT.PortMapping.1.InternalClient': '192.168.1.100',
            'Device.NAT.PortMapping.1.Protocol': 'TCP',
            'Device.NAT.PortMapping.1.Description': 'HTTP',
          });

      final result = await service.fetchForwardingRules();

      expect(result, hasLength(1));
      expect(result[0].description, 'HTTP');
      expect(result[0].externalPort, 80);
      expect(result[0].protocol, 'TCP');
    });
  });

  group('UspPortForwardingService — fetchTriggeringRules', () {
    test('fetches and transforms triggering rules', () async {
      when(() => mockUsp.get(any())).thenAnswer((_) async => <String, dynamic>{
            'Device.NAT.PortTrigger.1.Enable': true,
            'Device.NAT.PortTrigger.1.Description': 'FTP',
            'Device.NAT.PortTrigger.1.Port': 21,
            'Device.NAT.PortTrigger.1.PortEndRange': 21,
            'Device.NAT.PortTrigger.1.Protocol': 'TCP',
          });

      final result = await service.fetchTriggeringRules();

      expect(result, hasLength(1));
      expect(result[0].description, 'FTP');
      expect(result[0].triggerPort, 21);
    });
  });

  // ---------------------------------------------------------------------------
  // immediateToggleForwarding
  // ---------------------------------------------------------------------------

  group('UspPortForwardingService — immediateToggleForwarding', () {
    test('succeeds on UspSuccess', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());

      await service.immediateToggleForwarding(uspRowId('path.1.'), false);

      verify(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .called(1);
    });

    test('throws on UspFailure', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspFailure());

      expect(
        () => service.immediateToggleForwarding(uspRowId('path.1.'), false),
        throwsA(isA<WriteRefusedError>()),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // immediateAddForwarding
  // ---------------------------------------------------------------------------

  group('UspPortForwardingService — immediateAddForwarding', () {
    test('succeeds on UspSuccess', () async {
      when(() => mockUsp.add(any())).thenAnswer(
          (_) async => uspAddSuccess(['Device.NAT.PortMapping.1.']));

      await service.immediateAddForwarding(
        externalPort: 80,
        internalPort: 80,
        internalClient: '192.168.1.100',
        protocol: 'TCP',
      );

      verify(() => mockUsp.add(any())).called(1);
    });

    test('throws on UspFailure', () async {
      when(() => mockUsp.add(any()))
          .thenAnswer((_) async => uspFailure(errorMessage: 'Add rejected'));

      expect(
        () => service.immediateAddForwarding(
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
        ),
        throwsA(isA<WriteRefusedError>()),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // immediateToggleTriggering
  // ---------------------------------------------------------------------------

  group('UspPortForwardingService — immediateToggleTriggering', () {
    test('succeeds on UspSuccess', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());

      await service.immediateToggleTriggering(uspRowId('path.1.'), true);

      verify(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .called(1);
    });

    test('throws on UspFailure', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspFailure());

      expect(
        () => service.immediateToggleTriggering(uspRowId('path.1.'), true),
        throwsA(isA<WriteRefusedError>()),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // saveForwardingBatch
  // ---------------------------------------------------------------------------

  group('UspPortForwardingService — saveForwardingBatch', () {
    test('no-op when lists identical', () async {
      final rules = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.1.'),
          description: 'HTTP',
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];

      final result = await service.saveForwardingBatch(
        original: rules,
        current: List.of(rules),
      );

      expect(result.added, 0);
      expect(result.updated, 0);
      expect(result.deleted, 0);
    });

    test('delete removes items missing from current', () async {
      when(() => mockUsp.delete(any())).thenAnswer((_) async => uspSuccess());

      final original = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.1.'),
          description: 'HTTP',
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];

      final result = await service.saveForwardingBatch(
        original: original,
        current: [],
      );

      expect(result.deleted, 1);
      verify(() => mockUsp.delete(any())).called(1);
    });

    test('add creates items with null instancePath', () async {
      when(() => mockUsp.add(any())).thenAnswer(
          (_) async => uspAddSuccess(['Device.NAT.PortMapping.1.']));

      final current = [
        PortForwardingRuleUIModel(
          description: 'SSH',
          externalPort: 22,
          internalPort: 22,
          internalClient: '192.168.1.50',
          protocol: 'Both',
          enabled: true,
        ),
      ];

      final result = await service.saveForwardingBatch(
        original: [],
        current: current,
      );

      expect(result.added, 1);
      final captured = verify(() => mockUsp.add(captureAny())).captured;
      final items = captured[0] as List<Map<String, dynamic>>;
      final params = items[0]['params'] as Map<String, dynamic>;
      expect(params['ExternalPort'], 22);
      expect(params['InternalClient'], '192.168.1.50');
      expect(params['Protocol'], 'Both');
    });

    test('update detects changed content', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());

      final original = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.1.'),
          description: 'HTTP',
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];
      final current = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.1.'),
          description: 'HTTP',
          externalPort: 8080, // changed
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];

      final result = await service.saveForwardingBatch(
        original: original,
        current: current,
      );

      expect(result.updated, 1);
    });

    test('mixed batch: delete + add + update', () async {
      when(() => mockUsp.delete(any())).thenAnswer((_) async => uspSuccess());
      when(() => mockUsp.add(any())).thenAnswer(
          (_) async => uspAddSuccess(['Device.NAT.PortMapping.2.']));
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());

      final original = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.1.'),
          description: 'ToDelete',
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.2.'),
          description: 'ToUpdate',
          externalPort: 443,
          internalPort: 443,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];
      final current = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.2.'),
          description: 'ToUpdate',
          externalPort: 443,
          internalPort: 443,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: false, // changed
        ),
        PortForwardingRuleUIModel(
          description: 'NewRule',
          externalPort: 22,
          internalPort: 22,
          internalClient: '192.168.1.50',
          protocol: 'Both',
          enabled: true,
        ),
      ];

      final result = await service.saveForwardingBatch(
        original: original,
        current: current,
      );

      expect(result.deleted, 1);
      expect(result.added, 1);
      expect(result.updated, 1);
    });

    test('multi-item delete uses reverse-order sequential calls', () async {
      when(() => mockUsp.delete(any())).thenAnswer((_) async => uspSuccess());

      final original = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.1.'),
          description: 'Rule1',
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.2.'),
          description: 'Rule2',
          externalPort: 443,
          internalPort: 443,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];

      final result = await service.saveForwardingBatch(
        original: original,
        current: [],
      );

      expect(result.deleted, 2);
      verify(() => mockUsp.delete(any())).called(2);
    });

    // Moving a rule off a port and adding another on it in one save passes the
    // dialog's overlap check. If the Add goes first the old rule still holds the
    // port, and FW 2.0.3 stores the new one with ExternalPort = 0 (FWDEV#204).
    test('updates are sent before adds, so a freed port can be taken',
        () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());
      when(() => mockUsp.add(any())).thenAnswer(
          (_) async => uspAddSuccess(['Device.NAT.PortMapping.2.']));

      final moved = PortForwardingRuleUIModel(
        rowId: uspRowId('Device.NAT.PortMapping.1.'),
        description: 'A',
        externalPort: 80,
        internalPort: 80,
        internalClient: '192.168.1.100',
        protocol: 'TCP',
        enabled: true,
      );
      await service.saveForwardingBatch(
        original: [moved],
        current: [
          moved.copyWith(externalPort: 81),
          const PortForwardingRuleUIModel(
            description: 'B',
            externalPort: 80,
            internalPort: 80,
            internalClient: '192.168.1.101',
            protocol: 'TCP',
            enabled: true,
          ),
        ],
      );

      verifyInOrder([
        () => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')),
        () => mockUsp.add(any()),
      ]);
    });

    // FWDEV#204: "Range rules: send InternalPort = ExternalPort". A stored range
    // can carry another internal port (written before #1080); a toggle sends the
    // whole rule, so it must not send that value back.
    test('a range rule is saved with its start port as the internal port',
        () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());

      final stored = PortForwardingRuleUIModel(
        rowId: uspRowId('Device.NAT.PortMapping.1.'),
        description: 'Game',
        externalPort: 3074,
        externalPortEndRange: 3080,
        internalPort: 5000,
        internalClient: '192.168.1.100',
        protocol: 'Both',
        enabled: true,
      );
      await service.saveForwardingBatch(
        original: [stored],
        current: [stored.copyWith(enabled: false)],
      );

      final params = verify(() => mockUsp.set(captureAny(),
              allowPartial: any(named: 'allowPartial'))).captured.single
          as Map<String, dynamic>;
      expect(params['Device.NAT.PortMapping.1.InternalPort'], 3074);
    });

    test('multi-item add sends single batch call', () async {
      when(() => mockUsp.add(any())).thenAnswer((_) async => uspAddSuccess(
          ['Device.NAT.PortMapping.1.', 'Device.NAT.PortMapping.2.']));

      final current = [
        PortForwardingRuleUIModel(
          description: 'Rule1',
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
        PortForwardingRuleUIModel(
          description: 'Rule2',
          externalPort: 443,
          internalPort: 443,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];

      final result = await service.saveForwardingBatch(
        original: [],
        current: current,
      );

      expect(result.added, 2);
      verify(() => mockUsp.add(any())).called(1);
    });

    test('throws when all batch operations fail', () async {
      when(() => mockUsp.delete(any()))
          .thenAnswer((_) async => uspFailure(errorMessage: 'Delete rejected'));

      final original = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.1.'),
          description: 'HTTP',
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];

      expect(
        () => service.saveForwardingBatch(original: original, current: []),
        throwsA(isA<WriteRefusedError>()),
      );
    });

    // This test used to assert the opposite — "does not throw when some
    // operations succeed" — which is how a save that dropped a rule still
    // showed "saved". The rule the user deleted is still on the router.
    test('throws a partial failure when some operations fail', () async {
      // delete fails, add succeeds
      when(() => mockUsp.delete(any()))
          .thenAnswer((_) async => uspFailure(errorMessage: 'Delete rejected'));
      when(() => mockUsp.add(any())).thenAnswer(
          (_) async => uspAddSuccess(['Device.NAT.PortMapping.2.']));

      final original = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.1.'),
          description: 'ToDelete',
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];
      final current = [
        PortForwardingRuleUIModel(
          description: 'NewRule',
          externalPort: 22,
          internalPort: 22,
          internalClient: '192.168.1.50',
          protocol: 'Both',
          enabled: true,
        ),
      ];

      await expectLater(
        service.saveForwardingBatch(original: original, current: current),
        throwsA(isA<WritePartlyRefusedError>().having(
          // The neutral refusal keeps no router text (#2169); this one named
          // no reason, so its code is what is left of it.
          (e) => e.refusals.single.code,
          'the router\'s code',
          7004,
        )),
      );
    });

    // The page reads the router again only on a partial failure
    // (`saveReadingBackAfterPartialWrite`), and its notifier counts any other
    // error as "wrote nothing". Since #1666 `UspClient` throws a write the
    // router never answered; stopping the batch at that throw would have kept
    // the deleted rule on screen and in the shared lists.
    test(
        'a Delete that landed, then an Add the router never answered: a '
        'partial failure, so the page reads the router again (#1666)',
        () async {
      when(() => mockUsp.delete(any())).thenAnswer((_) async => uspSuccess());
      when(() => mockUsp.add(any()))
          .thenThrow(UspEnvelopeTestData.unansweredWrite('Add'));

      final original = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.1.'),
          description: 'ToDelete',
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];
      final current = [
        PortForwardingRuleUIModel(
          description: 'NewRule',
          externalPort: 22,
          internalPort: 22,
          internalClient: '192.168.1.50',
          protocol: 'Both',
          enabled: true,
        ),
      ];

      await expectLater(
        service.saveForwardingBatch(original: original, current: current),
        throwsA(isA<WritePartlyRefusedError>().having(
          // The neutral refusal keeps no client text (#2169): an unanswered
          // write is its 9999.
          (e) => e.refusals.single.code,
          "the client's own code",
          9999,
        )),
      );
      verify(() => mockUsp.delete(['path.1.'])).called(1);
    });
  });

  // ---------------------------------------------------------------------------
  // saveTriggeringBatch
  // ---------------------------------------------------------------------------

  group('UspPortForwardingService — saveTriggeringBatch', () {
    test('no-op when lists identical', () async {
      final rules = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
          forwardRules: [
            PortTriggerForwardRuleUIModel(
              forwardPort: 1024,
              forwardPortEndRange: 1030,
              forwardProtocol: 'TCP',
            ),
          ],
        ),
      ];

      final result = await service.saveTriggeringBatch(
        original: rules,
        current: List.of(rules),
      );

      expect(result.added, 0);
      expect(result.updated, 0);
      expect(result.deleted, 0);
    });

    test('delete removes items missing from current', () async {
      when(() => mockUsp.delete(any())).thenAnswer((_) async => uspSuccess());

      final original = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
        ),
      ];

      final result = await service.saveTriggeringBatch(
        original: original,
        current: [],
      );

      expect(result.deleted, 1);
      verify(() => mockUsp.delete(any())).called(1);
    });

    test('add creates parent + forward rules', () async {
      when(() => mockUsp.add(any())).thenAnswer(
          (_) async => uspAddSuccess(['Device.NAT.PortTrigger.5.']));

      final current = [
        PortTriggeringRuleUIModel(
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
          forwardRules: [
            PortTriggerForwardRuleUIModel(
              forwardPort: 1024,
              forwardPortEndRange: 1030,
              forwardProtocol: 'TCP',
            ),
            PortTriggerForwardRuleUIModel(
              forwardPort: 2048,
              forwardProtocol: 'UDP',
            ),
          ],
        ),
      ];

      final result = await service.saveTriggeringBatch(
        original: [],
        current: current,
      );

      expect(result.added, 1);
      // 1 parent add + 2 forward rule adds = 3 total add calls
      verify(() => mockUsp.add(any())).called(3);
    });

    test('add with no forward rules creates parent only', () async {
      when(() => mockUsp.add(any())).thenAnswer(
          (_) async => uspAddSuccess(['Device.NAT.PortTrigger.5.']));

      final current = [
        PortTriggeringRuleUIModel(
          enabled: true,
          description: 'Simple',
          triggerPort: 5060,
          triggerProtocol: 'UDP',
        ),
      ];

      final result = await service.saveTriggeringBatch(
        original: [],
        current: current,
      );

      expect(result.added, 1);
      verify(() => mockUsp.add(any())).called(1);
    });

    // Same reason as forwarding: a trigger moved off a port must free it before
    // a new trigger is Added on it.
    test('updates are sent before adds, so a freed trigger port can be taken',
        () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());
      when(() => mockUsp.add(any())).thenAnswer(
          (_) async => uspAddSuccess(['Device.NAT.PortTrigger.2.']));

      final moved = PortTriggeringRuleUIModel(
        rowId: uspRowId('Device.NAT.PortTrigger.1.'),
        enabled: true,
        description: 'A',
        triggerPort: 9000,
        triggerProtocol: 'Both',
      );
      await service.saveTriggeringBatch(
        original: [moved],
        current: [
          moved.copyWith(triggerPort: 9001),
          const PortTriggeringRuleUIModel(
            enabled: true,
            description: 'B',
            triggerPort: 9000,
            triggerProtocol: 'Both',
          ),
        ],
      );

      verifyInOrder([
        () => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')),
        () => mockUsp.add(any()),
      ]);
    });

    // The forward rule's Add result was never read, so a refused forward rule
    // left a trigger with nothing to open and the save still said "saved".
    test('a refused forward rule fails the save', () async {
      var calls = 0;
      when(() => mockUsp.add(any())).thenAnswer((_) async => calls++ == 0
          ? uspAddSuccess(['Device.NAT.PortTrigger.5.'])
          : uspFailure(errorMessage: 'ErrorRulesOverlap: forwarded'));

      final current = [
        PortTriggeringRuleUIModel(
          enabled: true,
          description: 'Chat',
          triggerPort: 9000,
          triggerProtocol: 'Both',
          forwardRules: const [
            PortTriggerForwardRuleUIModel(
              forwardPort: 9100,
              forwardProtocol: 'Both',
            ),
          ],
        ),
      ];

      await expectLater(
        service.saveTriggeringBatch(original: [], current: current),
        throwsA(isA<WritePartlyRefusedError>().having(
          // The neutral refusal keeps no router text (#2169): the reason the
          // router named is what is left of it.
          (e) => e.refusals.single.reason,
          'the router\'s reason',
          RefusalReason.rulesOverlap,
        )),
      );
    });

    // A success that names no instance left the forward rules unwritten and
    // recorded nothing, so the save reported "saved".
    test('a parent Add that names no instance fails the save', () async {
      when(() => mockUsp.add(any())).thenAnswer((_) async => uspAddSuccess([]));

      final current = [
        const PortTriggeringRuleUIModel(
          enabled: true,
          description: 'Chat',
          triggerPort: 9000,
          triggerProtocol: 'Both',
          forwardRules: [
            PortTriggerForwardRuleUIModel(
              forwardPort: 9100,
              forwardProtocol: 'Both',
            ),
          ],
        ),
      ];

      await expectLater(
        service.saveTriggeringBatch(original: [], current: current),
        throwsA(isA<WritePartlyRefusedError>()),
      );
      verify(() => mockUsp.add(any())).called(1);
    });

    test('add skips forward rules when parent ADD fails', () async {
      when(() => mockUsp.add(any()))
          .thenAnswer((_) async => uspFailure(errorMessage: 'Add rejected'));

      final current = [
        PortTriggeringRuleUIModel(
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
          forwardRules: [
            PortTriggerForwardRuleUIModel(
              forwardPort: 1024,
              forwardProtocol: 'TCP',
            ),
          ],
        ),
      ];

      // All ops failed → throws
      expect(
        () => service.saveTriggeringBatch(original: [], current: current),
        throwsA(isA<WriteRefusedError>()),
      );

      // Only parent add called, forward rule add NOT called
      verify(() => mockUsp.add(any())).called(1);
    });

    test('update detects changed parent fields', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());

      final original = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
        ),
      ];
      final current = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.1.'),
          enabled: false, // changed
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
        ),
      ];

      final result = await service.saveTriggeringBatch(
        original: original,
        current: current,
      );

      expect(result.updated, 1);
    });

    // -------------------------------------------------------------------------
    // #1061 regression: editing the forwarded-port of an EXISTING trigger must
    // persist. Before the fix, saveTriggeringBatch only patched parent-level
    // fields and never touched the nested Rule.* sub-table, so the edit was
    // silently dropped.
    // -------------------------------------------------------------------------

    test('#1061: editing forwarded-port of existing rule issues Set on Rule.*',
        () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());

      final original = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('Device.NAT.PortTrigger.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
          forwardRules: [
            PortTriggerForwardRuleUIModel(
              rowId: uspRowId('Device.NAT.PortTrigger.1.Rule.1.'),
              forwardPort: 1024,
              forwardPortEndRange: 1030,
              forwardProtocol: 'TCP',
            ),
          ],
        ),
      ];
      final current = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('Device.NAT.PortTrigger.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
          forwardRules: [
            PortTriggerForwardRuleUIModel(
              rowId: uspRowId('Device.NAT.PortTrigger.1.Rule.1.'),
              forwardPort: 2048, // changed
              forwardPortEndRange: 2050, // changed
              forwardProtocol: 'UDP', // changed
            ),
          ],
        ),
      ];

      await service.saveTriggeringBatch(original: original, current: current);

      // The forward-rule edit is reconciled via an in-place Set carrying the
      // Rule.{j} param paths with the NEW values.
      final captured = verify(() => mockUsp.set(captureAny())).captured;
      expect(captured, hasLength(1));
      final params = captured.first as Map<String, dynamic>;
      expect(params['Device.NAT.PortTrigger.1.Rule.1.Port'], 2048);
      expect(params['Device.NAT.PortTrigger.1.Rule.1.PortEndRange'], 2050);
      expect(params['Device.NAT.PortTrigger.1.Rule.1.Protocol'], 'UDP');
    });

    // This Set's partial result was logged as a warning and the save went on
    // to report "saved" with the old forwarded ports still on the router.
    test('a refused forward-rule edit fails the save', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspFailure(
              path: 'Device.NAT.PortTrigger.1.Rule.1.Port',
              errorCode: 7012,
              errorMessage: 'ErrorRulesOverlap: forwarded'));

      final fwd = PortTriggerForwardRuleUIModel(
        rowId: uspRowId('Device.NAT.PortTrigger.1.Rule.1.'),
        forwardPort: 1024,
        forwardProtocol: 'Both',
      );
      final original = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('Device.NAT.PortTrigger.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'Both',
          forwardRules: [fwd],
        ),
      ];
      final current = [
        original.single.copyWith(forwardRules: [
          PortTriggerForwardRuleUIModel(
            rowId: uspRowId('Device.NAT.PortTrigger.1.Rule.1.'),
            forwardPort: 2048,
            forwardProtocol: 'Both',
          ),
        ]),
      ];

      await expectLater(
        service.saveTriggeringBatch(original: original, current: current),
        throwsA(isA<WriteRefusedError>().having(
          // The neutral refusal keeps no router text (#2169): the reason the
          // router named is what is left of it.
          (e) => e.refusals.single.reason,
          'the router\'s reason',
          RefusalReason.rulesOverlap,
        )),
      );
    });

    test('#1061: adding a forward rule to existing trigger calls add on Rule.',
        () async {
      when(() => mockUsp.add(any())).thenAnswer(
          (_) async => uspAddSuccess(['Device.NAT.PortTrigger.1.Rule.2.']));

      final original = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('Device.NAT.PortTrigger.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
          forwardRules: [
            PortTriggerForwardRuleUIModel(
              rowId: uspRowId('Device.NAT.PortTrigger.1.Rule.1.'),
              forwardPort: 1024,
              forwardProtocol: 'TCP',
            ),
          ],
        ),
      ];
      final current = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('Device.NAT.PortTrigger.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
          forwardRules: [
            PortTriggerForwardRuleUIModel(
              rowId: uspRowId('Device.NAT.PortTrigger.1.Rule.1.'),
              forwardPort: 1024,
              forwardProtocol: 'TCP',
            ),
            PortTriggerForwardRuleUIModel(
              // new local rule, no instancePath yet
              forwardPort: 3000,
              forwardProtocol: 'UDP',
            ),
          ],
        ),
      ];

      await service.saveTriggeringBatch(original: original, current: current);

      final captured = verify(() => mockUsp.add(captureAny())).captured;
      expect(captured, hasLength(1));
      final items = captured.first as List;
      expect(items.first['path'], 'Device.NAT.PortTrigger.1.Rule.');
      expect(items.first['params']['Port'], 3000);
      expect(items.first['params']['Protocol'], 'UDP');
    });

    test('#1061: removing a forward rule from existing trigger calls delete',
        () async {
      when(() => mockUsp.delete(any())).thenAnswer((_) async => uspSuccess());

      final original = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('Device.NAT.PortTrigger.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
          forwardRules: [
            PortTriggerForwardRuleUIModel(
              rowId: uspRowId('Device.NAT.PortTrigger.1.Rule.1.'),
              forwardPort: 1024,
              forwardProtocol: 'TCP',
            ),
            PortTriggerForwardRuleUIModel(
              rowId: uspRowId('Device.NAT.PortTrigger.1.Rule.2.'),
              forwardPort: 3000,
              forwardProtocol: 'UDP',
            ),
          ],
        ),
      ];
      final current = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('Device.NAT.PortTrigger.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
          forwardRules: [
            PortTriggerForwardRuleUIModel(
              rowId: uspRowId('Device.NAT.PortTrigger.1.Rule.1.'),
              forwardPort: 1024,
              forwardProtocol: 'TCP',
            ),
          ],
        ),
      ];

      await service.saveTriggeringBatch(original: original, current: current);

      final captured = verify(() => mockUsp.delete(captureAny())).captured;
      expect(captured, hasLength(1));
      expect(captured.first, ['Device.NAT.PortTrigger.1.Rule.2.']);
    });

    test('#1061: unchanged forward rules issue no Rule.* operations', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());

      final rule = PortTriggeringRuleUIModel(
        rowId: uspRowId('Device.NAT.PortTrigger.1.'),
        enabled: true,
        description: 'FTP',
        triggerPort: 21,
        triggerProtocol: 'TCP',
        forwardRules: [
          PortTriggerForwardRuleUIModel(
            rowId: uspRowId('Device.NAT.PortTrigger.1.Rule.1.'),
            forwardPort: 1024,
            forwardProtocol: 'TCP',
          ),
        ],
      );
      // Only the parent-level field (enabled) changes; forward rules identical.
      final current = [rule.copyWith(enabled: false)];

      await service.saveTriggeringBatch(original: [rule], current: current);

      // Parent Set fires once (Enable). No forward Set/add/delete.
      verifyNever(() => mockUsp.add(any()));
      verifyNever(() => mockUsp.delete(any()));
    });

    test('mixed batch: delete + add + update', () async {
      when(() => mockUsp.delete(any())).thenAnswer((_) async => uspSuccess());
      when(() => mockUsp.add(any())).thenAnswer(
          (_) async => uspAddSuccess(['Device.NAT.PortTrigger.9.']));
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => uspSuccess());

      final original = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.1.'),
          enabled: true,
          description: 'ToDelete',
          triggerPort: 21,
          triggerProtocol: 'TCP',
        ),
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.2.'),
          enabled: true,
          description: 'ToUpdate',
          triggerPort: 5060,
          triggerProtocol: 'UDP',
        ),
      ];
      final current = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.2.'),
          enabled: false, // changed
          description: 'ToUpdate',
          triggerPort: 5060,
          triggerProtocol: 'UDP',
        ),
        PortTriggeringRuleUIModel(
          enabled: true,
          description: 'NewTrigger',
          triggerPort: 80,
          triggerProtocol: 'TCP',
        ),
      ];

      final result = await service.saveTriggeringBatch(
        original: original,
        current: current,
      );

      expect(result.deleted, 1);
      expect(result.added, 1);
      expect(result.updated, 1);
    });

    test('multi-item delete uses reverse-order sequential calls', () async {
      when(() => mockUsp.delete(any())).thenAnswer((_) async => uspSuccess());

      final original = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.1.'),
          enabled: true,
          description: 'Trigger1',
          triggerPort: 21,
          triggerProtocol: 'TCP',
        ),
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.2.'),
          enabled: true,
          description: 'Trigger2',
          triggerPort: 5060,
          triggerProtocol: 'UDP',
        ),
      ];

      final result = await service.saveTriggeringBatch(
        original: original,
        current: [],
      );

      expect(result.deleted, 2);
      verify(() => mockUsp.delete(any())).called(2);
    });

    test('throws when all batch operations fail', () async {
      when(() => mockUsp.delete(any()))
          .thenAnswer((_) async => uspFailure(errorMessage: 'Delete rejected'));

      final original = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
        ),
      ];

      expect(
        () => service.saveTriggeringBatch(original: original, current: []),
        throwsA(isA<WriteRefusedError>()),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // Error handling — transport layer exceptions
  // ---------------------------------------------------------------------------

  group('UspPortForwardingService — transport error handling', () {
    test('fetchForwardingRules maps USP error to ServiceError', () async {
      when(() => mockUsp.get(any()))
          .thenThrow('Get failed: Transport error: HTTP error: HTTP 504');

      expect(
        () => service.fetchForwardingRules(),
        throwsA(isA<ServiceError>()),
      );
    });

    test('fetchTriggeringRules maps USP error to ServiceError', () async {
      when(() => mockUsp.get(any()))
          .thenThrow('Get failed: Transport error: HTTP error: HTTP 504');

      expect(
        () => service.fetchTriggeringRules(),
        throwsA(isA<ServiceError>()),
      );
    });

    test('saveForwardingBatch maps transport error to ServiceError', () async {
      when(() => mockUsp.delete(any())).thenThrow(
          'Delete failed: Protocol error: invalid path (code: 7004)');

      final original = [
        PortForwardingRuleUIModel(
          rowId: uspRowId('path.1.'),
          description: 'HTTP',
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
          enabled: true,
        ),
      ];

      expect(
        () => service.saveForwardingBatch(original: original, current: []),
        throwsA(isA<ServiceError>()),
      );
    });

    test('saveTriggeringBatch maps transport error to ServiceError', () async {
      when(() => mockUsp.delete(any())).thenThrow(
          'Delete failed: Protocol error: invalid path (code: 7004)');

      final original = [
        PortTriggeringRuleUIModel(
          rowId: uspRowId('path.1.'),
          enabled: true,
          description: 'FTP',
          triggerPort: 21,
          triggerProtocol: 'TCP',
        ),
      ];

      expect(
        () => service.saveTriggeringBatch(original: original, current: []),
        throwsA(isA<ServiceError>()),
      );
    });

    test('immediateToggleForwarding maps transport error', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenThrow('Set failed: Transport error: HTTP error: HTTP 504');

      expect(
        () => service.immediateToggleForwarding(uspRowId('path.1.'), false),
        throwsA(isA<NetworkError>()),
      );
    });

    test('immediateAddForwarding maps transport error', () async {
      when(() => mockUsp.add(any()))
          .thenThrow('Add failed: Transport error: HTTP error: HTTP 504');

      expect(
        () => service.immediateAddForwarding(
          externalPort: 80,
          internalPort: 80,
          internalClient: '192.168.1.100',
          protocol: 'TCP',
        ),
        throwsA(isA<NetworkError>()),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // FWDEV#204 refusals (#1775): the reason the router names reaches the error
  // ---------------------------------------------------------------------------

  // The bench's shape (refusedSetEnvelope) and its measured messages.
  group('UspPortForwardingService — a refused save keeps the router reason',
      () {
    PortForwardingRuleUIModel rule({int externalPort = 18300}) =>
        PortForwardingRuleUIModel(
          rowId: uspRowId('Device.NAT.PortMapping.2.'),
          description: 'zz204-c',
          externalPort: externalPort,
          internalPort: 80,
          internalClient: '192.168.1.156',
          protocol: 'TCP',
          enabled: true,
        );

    test('an edit onto another rule\'s port: ErrorRulesOverlap', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => refusedSetEnvelope(
              instancePath: 'Device.NAT.PortMapping.2.',
              refusedLeaf: 'ExternalPort',
              message: 'ErrorRulesOverlap: external port 18080 is already '
                  'forwarded.',
              otherLeaves: ['ExternalPortEndRange', 'Protocol']));

      await expectLater(
        service.saveForwardingBatch(
            original: [rule()], current: [rule(externalPort: 18080)]),
        throwsA(carriesRefusalReason(RefusalReason.rulesOverlap)),
      );
    });

    test('a range edit: the refused leaf is not the first one listed',
        () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => refusedSetEnvelope(
              instancePath: 'Device.NAT.PortMapping.2.',
              refusedLeaf: 'ExternalPortEndRange',
              message: 'ErrorRulesOverlap: external ports 18070-18090 are '
                  'already forwarded.',
              otherLeaves: ['ExternalPort', 'InternalPort', 'Description']));

      final range = PortForwardingRuleUIModel(
        rowId: uspRowId('Device.NAT.PortMapping.2.'),
        description: 'zz204-r',
        externalPort: 18300,
        externalPortEndRange: 18310,
        internalPort: 18300,
        internalClient: '192.168.1.156',
        protocol: 'TCP',
        enabled: true,
      );
      await expectLater(
        service.saveForwardingBatch(original: [
          range
        ], current: [
          range.copyWith(externalPort: 18070, externalPortEndRange: 18090)
        ]),
        throwsA(carriesRefusalReason(RefusalReason.rulesOverlap)),
      );
    });

    test('a trigger whose name is too long: ErrorDescriptionTooLong', () async {
      when(() => mockUsp.set(any(), allowPartial: any(named: 'allowPartial')))
          .thenAnswer((_) async => refusedSetEnvelope(
                instancePath: 'Device.NAT.PortTrigger.1.',
                refusedLeaf: 'Description',
                message: 'ErrorDescriptionTooLong: at most 32 bytes.',
              ));

      final trigger = PortTriggeringRuleUIModel(
        rowId: uspRowId('Device.NAT.PortTrigger.1.'),
        enabled: true,
        description: 'zz204-t',
        triggerPort: 19000,
        triggerProtocol: 'Both',
      );
      await expectLater(
        service.saveTriggeringBatch(
          original: [trigger],
          current: [trigger.copyWith(description: 'y' * 33)],
        ),
        throwsA(carriesRefusalReason(RefusalReason.descriptionTooLong)),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // A refused Add (usp-client 0.14.0, linksys/usp_framework#114)
  // ---------------------------------------------------------------------------

  // The router creates the row and refuses a parameter; 0.14.0 reports it. The
  // row is deleted, so a retry adds one row, not a second.
  group('UspPortForwardingService — a refused Add is undone', () {
    setUp(() {
      when(() => mockUsp.delete(any()))
          .thenAnswer((_) async => UspAddRefusalTestData.accepted);
    });

    test(
        'a 26th trigger: the parent is deleted, no forward rule is added '
        'under it, and the save wrote nothing', () async {
      const parent = 'Device.NAT.PortTrigger.26.';
      when(() => mockUsp.add(any())).thenAnswer((_) async =>
          UspAddRefusalTestData.refusedAdd(
              instances: [parent], refusedRow: parent));

      await expectLater(
        service.saveTriggeringBatch(original: const [], current: [
          PortTriggeringRuleUIModel(
            enabled: true,
            description: 'zz',
            triggerPort: 19490,
            triggerProtocol: 'TCP',
            forwardRules: const [
              PortTriggerForwardRuleUIModel(
                  forwardPort: 19500, forwardProtocol: 'TCP'),
            ],
          ),
        ]),
        throwsA(allOf(
          isA<WriteRefusedError>(),
          carriesRefusalReason(RefusalReason.tooManyRules),
        )),
      );
      verify(() => mockUsp.delete([parent])).called(1);
      verify(() => mockUsp.add(any())).called(1);
    });

    test(
        'a refused parent the delete could not remove gets no forward rule '
        'either, and the page reads the router', () async {
      const parent = 'Device.NAT.PortTrigger.26.';
      when(() => mockUsp.add(any())).thenAnswer((_) async =>
          UspAddRefusalTestData.refusedAdd(
              instances: [parent], refusedRow: parent));
      when(() => mockUsp.delete(any()))
          .thenThrow('Delete failed: Transport error: Request timeout');

      await expectLater(
        service.saveTriggeringBatch(original: const [], current: [
          PortTriggeringRuleUIModel(
            enabled: true,
            description: 'zz',
            triggerPort: 19490,
            triggerProtocol: 'TCP',
            forwardRules: const [
              PortTriggerForwardRuleUIModel(
                  forwardPort: 19500, forwardProtocol: 'TCP'),
            ],
          ),
        ]),
        throwsA(isA<WritePartlyRefusedError>()),
      );
      verify(() => mockUsp.add(any())).called(1);
    });

    test('a refused forwarding rule in a batch is deleted', () async {
      const row = 'Device.NAT.PortMapping.51.';
      when(() => mockUsp.add(any()))
          .thenAnswer((_) async => UspAddRefusalTestData.refusedAdd(
              instances: [row],
              refusedRow: row,
              refusedParam: 'ExternalPort',
              message: 'ErrorTooManyRules: at most 50 single port forwarding '
                  'rules.'));

      await expectLater(
        service.saveForwardingBatch(original: const [], current: [
          PortForwardingRuleUIModel(
            description: 'zz',
            externalPort: 18080,
            internalPort: 80,
            internalClient: '192.168.1.156',
            protocol: 'TCP',
            enabled: true,
          ),
        ]),
        throwsA(isA<WriteRefusedError>()),
      );
      verify(() => mockUsp.delete([row])).called(1);
    });

    test('a refused quick add from the dashboard is deleted', () async {
      const row = 'Device.NAT.PortMapping.3.';
      when(() => mockUsp.add(any())).thenAnswer((_) async =>
          UspAddRefusalTestData.refusedAdd(
              instances: [row],
              refusedRow: row,
              refusedParam: 'InternalClient',
              message:
                  "ErrorInvalidInternalServerIPAddress: '192.168.1.1' is not "
                  'a LAN host address.'));

      await expectLater(
        service.immediateAddForwarding(
          externalPort: 18201,
          internalPort: 80,
          internalClient: '192.168.1.1',
          protocol: 'TCP',
        ),
        throwsA(allOf(
          isA<WriteRefusedError>(),
          carriesRefusalReason(RefusalReason.invalidInternalServerIpAddress),
        )),
      );
      verify(() => mockUsp.delete([row])).called(1);
    });
  });
}
