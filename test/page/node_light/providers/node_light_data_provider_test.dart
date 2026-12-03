import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';

import '../../../mocks/test_data/node_light_test_data.dart';

class MockUspNodeLightService extends Mock implements UspNodeLightService {}

void main() {
  late MockUspNodeLightService service;
  late ProviderContainer container;

  setUp(() {
    service = MockUspNodeLightService();
    container = ProviderContainer(overrides: [
      uspNodeLightServiceProvider.overrideWithValue(service),
    ]);
  });

  tearDown(() => container.dispose());

  test('reads the table the first time it is asked', () async {
    when(() => service.fetch())
        .thenAnswer((_) async => NodeLightTestData.uiModel());

    expect(await container.read(nodeLightDataProvider.future),
        NodeLightTestData.uiModel());
    verify(() => service.fetch()).called(1);
  });

  test('holds unsupported as data, not as an error', () async {
    when(() => service.fetch())
        .thenAnswer((_) async => const NodeLightsUIModel.unsupported());

    await container.read(nodeLightDataProvider.future);

    final state = container.read(nodeLightDataProvider);
    expect(state.hasError, isFalse);
    expect(state.value?.isSupported, isFalse);
  });

  test('a failed read is an error holding the ServiceError', () async {
    when(() => service.fetch()).thenThrow(const NetworkError());
    container.listen(nodeLightDataProvider, (_, __) {});

    await expectLater(container.read(nodeLightDataProvider.future),
        throwsA(isA<NetworkError>()));
    expect(container.read(nodeLightDataProvider).error, isA<NetworkError>());
  });

  group('refresh', () {
    setUp(() async {
      when(() => service.fetch())
          .thenAnswer((_) async => NodeLightTestData.uiModel());
      container.listen(nodeLightDataProvider, (_, __) {});
      await container.read(nodeLightDataProvider.future);
    });

    test('reads past the cache and holds the new table', () async {
      final joined = NodeLightTestData.uiModel(identifyLights: [
        NodeLightTestData.identifyKey(NodeLightTestData.controllerMac, 1),
        NodeLightTestData.identifyKey('02:00:00:00:00:07', 7),
      ]);
      when(() => service.fetch(fresh: true)).thenAnswer((_) async => joined);

      await container.read(nodeLightDataProvider.notifier).refresh();

      expect(container.read(nodeLightDataProvider).value, joined);
      verify(() => service.fetch(fresh: true)).called(1);
    });

    test('keeps the last table while it reads', () async {
      final answer = Completer<NodeLightsUIModel>();
      when(() => service.fetch(fresh: true)).thenAnswer((_) => answer.future);

      final refreshing =
          container.read(nodeLightDataProvider.notifier).refresh();

      final state = container.read(nodeLightDataProvider);
      expect(state.isLoading, isTrue);
      expect(state.value, NodeLightTestData.uiModel());
      answer.complete(NodeLightTestData.uiModel());
      await refreshing;
    });

    test('a failed read holds the error beside the last table', () async {
      when(() => service.fetch(fresh: true)).thenThrow(const NetworkError());

      await container.read(nodeLightDataProvider.notifier).refresh();

      final state = container.read(nodeLightDataProvider);
      expect(state.error, isA<NetworkError>());
      expect(state.valueOrNull, NodeLightTestData.uiModel());
    });

    test('an error that is not a ServiceError ends the read, so later ones run',
        () async {
      when(() => service.fetch(fresh: true)).thenThrow(StateError('a bug'));

      await container.read(nodeLightDataProvider.notifier).refresh();

      final state = container.read(nodeLightDataProvider);
      expect(state.isLoading, isFalse);
      expect(state.error, isA<UnexpectedError>());

      when(() => service.fetch(fresh: true))
          .thenAnswer((_) async => NodeLightTestData.uiModel());
      await container.read(nodeLightDataProvider.notifier).refresh();
      expect(container.read(nodeLightDataProvider).hasError, isFalse);
    });

    test('does nothing while a read is on its way', () async {
      final answer = Completer<NodeLightsUIModel>();
      when(() => service.fetch(fresh: true)).thenAnswer((_) => answer.future);

      final first = container.read(nodeLightDataProvider.notifier).refresh();
      await container.read(nodeLightDataProvider.notifier).refresh();
      answer.complete(NodeLightTestData.uiModel());
      await first;

      verify(() => service.fetch(fresh: true)).called(1);
    });
  });

  test('a refresh before the first read has finished reads once', () async {
    final answer = Completer<NodeLightsUIModel>();
    when(() => service.fetch()).thenAnswer((_) => answer.future);
    container.listen(nodeLightDataProvider, (_, __) {});

    await container.read(nodeLightDataProvider.notifier).refresh();
    answer.complete(NodeLightTestData.uiModel());
    await container.read(nodeLightDataProvider.future);

    verify(() => service.fetch()).called(1);
    verifyNever(() => service.fetch(fresh: true));
  });
}
