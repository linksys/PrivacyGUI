import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/providers/night_mode_provider.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';

import '../../../mocks/provider_overrides/mock_node_light.dart';
import '../../../mocks/test_data/node_light_test_data.dart';

class MockUspNodeLightService extends Mock implements UspNodeLightService {}

class MockUspMutationLock extends Mock implements UspMutationLock {}

void main() {
  const target = NightModeSetting.scheduled(NightModeWindow(1, 6));

  late MockUspNodeLightService service;
  late MockUspMutationLock lock;
  late FixedNodeLightDataNotifier lights;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(const NightModeSetting.off());
    registerFallbackValue(Duration.zero);
  });

  setUp(() {
    service = MockUspNodeLightService();
    lock = MockUspMutationLock();
    lights = FixedNodeLightDataNotifier(NodeLightTestData.uiModel());
    when(() => lock.withLock<void>(any(), timeout: any(named: 'timeout')))
        .thenAnswer(
            (i) => (i.positionalArguments.first as Future<void> Function())());
    container = ProviderContainer(overrides: [
      uspNodeLightServiceProvider.overrideWithValue(service),
      uspMutationLockProvider.overrideWithValue(lock),
      nodeLightDataProvider.overrideWith(() => lights),
    ]);
  });

  tearDown(() => container.dispose());

  test('writes inside the mutation lock, then reads the lights again',
      () async {
    when(() => service.saveNightMode(any())).thenAnswer((_) async {});

    await container.read(nightModeProvider.notifier).save(target);

    verify(() =>
            lock.withLock<void>(any(), timeout: NightModeNotifier.saveTimeout))
        .called(1);
    verify(() => service.saveNightMode(target)).called(1);
    expect(lights.refreshes, 1);
  });

  test('a failed save reads the lights again, then throws', () async {
    when(() => service.saveNightMode(any()))
        .thenThrow(const SavePartlyAppliedError(NetworkError()));

    await expectLater(container.read(nightModeProvider.notifier).save(target),
        throwsA(isA<SavePartlyAppliedError>()));
    expect(lights.refreshes, 1);
  });

  test('a save that landed but could not be read back is unconfirmed',
      () async {
    when(() => service.saveNightMode(any())).thenAnswer((_) async {});
    lights = FixedNodeLightDataNotifier(NodeLightTestData.uiModel(),
        refreshError: const NetworkError());
    final unconfirmed = ProviderContainer(overrides: [
      uspNodeLightServiceProvider.overrideWithValue(service),
      uspMutationLockProvider.overrideWithValue(lock),
      nodeLightDataProvider.overrideWith(() => lights),
    ]);
    addTearDown(unconfirmed.dispose);
    // The card that opens the dialog shows only once the lights were read
    await unconfirmed.read(nodeLightDataProvider.future);

    await expectLater(
      unconfirmed.read(nightModeProvider.notifier).save(target),
      throwsA(isA<SavedButUnconfirmedError>()
          .having((e) => e.cause, 'cause', isA<NetworkError>())),
    );
  });

  test('a failed save stays its own error even when the read fails too',
      () async {
    when(() => service.saveNightMode(any()))
        .thenThrow(const SavePartlyAppliedError(NetworkError()));
    lights = FixedNodeLightDataNotifier(NodeLightTestData.uiModel(),
        refreshError: const NetworkError());
    final both = ProviderContainer(overrides: [
      uspNodeLightServiceProvider.overrideWithValue(service),
      uspMutationLockProvider.overrideWithValue(lock),
      nodeLightDataProvider.overrideWith(() => lights),
    ]);
    addTearDown(both.dispose);
    await both.read(nodeLightDataProvider.future);

    await expectLater(both.read(nightModeProvider.notifier).save(target),
        throwsA(isA<SavePartlyAppliedError>()));
  });
}
