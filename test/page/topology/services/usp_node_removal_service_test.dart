import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/topology/services/usp_node_removal_service.dart';

class MockUspClient extends Mock implements UspClient {}

void main() {
  const command = 'Device.Hosts.X_LINKSYS_RemoveHost()';
  const node = 'AA:BB:CC:DD:EE:02';

  late MockUspClient mockUsp;
  late UspNodeRemovalService service;

  setUp(() {
    mockUsp = MockUspClient();
    service = UspNodeRemovalService(mockUsp);
  });

  void answers(Map<String, dynamic> output) {
    when(() => mockUsp.operate(any(), args: any(named: 'args')))
        .thenAnswer((_) async => output);
  }

  /// The string `UspClient` throws for a refused synchronous Operate
  /// (`_operateRefusal`, #1533), which the mapper reads the code back from.
  void refuses(int code) {
    when(() => mockUsp.operate(any(), args: any(named: 'args'))).thenThrow(
      'Operate failed: Operation error: $command refused: '
      'Request denied (code: $code)',
    );
  }

  group('UspNodeRemovalService - removeHost', () {
    test('sends RemoveHost with the MAC as MACAddress', () async {
      answers({'Status': 'Removed'});

      await service.removeHost(node);

      verify(() => mockUsp.operate(command, args: {'MACAddress': node}))
          .called(1);
    });

    test('Removed is a success', () async {
      answers({'Status': 'Removed'});

      await expectLater(service.removeHost(node), completes);
    });

    // No record for that MAC leaves the same table as a removal: the node is
    // gone from the topology either way.
    test('NotFound is a success', () async {
      answers({'Status': 'NotFound'});

      await expectLater(service.removeHost(node), completes);
    });

    // The router answered, and not with a removal the definition names: a
    // refusal with no code, which the page tells apart from every other
    // failure.
    test('a Status the definition does not name is a refusal with no code',
        () async {
      answers({'Status': 'Failed'});

      await expectLater(
        service.removeHost(node),
        throwsA(isA<UspCompleteFailureError>()
            .having((e) => e.code, 'code', isNull)),
      );
    });

    // A refused Operate throws before this; an answer with no Status is the
    // command done, as UspAdminService reads one, and the refetch shows the
    // table.
    test('no Status is taken as the command done', () async {
      answers({});

      await expectLater(service.removeHost(node), completes);
    });

    for (final code in [7002, 7004, 7022]) {
      test('a $code refusal keeps its code', () async {
        refuses(code);

        await expectLater(
          service.removeHost(node),
          throwsA(isA<UspCompleteFailureError>()
              .having((e) => e.code, 'code', code)),
        );
      });
    }

    test('maps a transport failure to ServiceError', () async {
      when(() => mockUsp.operate(any(), args: any(named: 'args')))
          .thenThrow('Operate failed: Transport error: Connection refused');

      await expectLater(
        service.removeHost(node),
        throwsA(isA<ConnectivityError>()),
      );
    });
  });

  group('uspNodeRemovalServiceProvider', () {
    test('without a USP client is ServiceNotInitializedError', () {
      final c = ProviderContainer(overrides: [
        uspClientProvider.overrideWithValue(null),
      ]);
      addTearDown(c.dispose);

      expect(
        () => c.read(uspNodeRemovalServiceProvider),
        throwsA(isA<ServiceNotInitializedError>()),
      );
    });
  });
}
