import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_actions_notifier.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/services/mac_filter_service.dart';

import '../../../mocks/provider_overrides/mock_mac_filter.dart'
    show FixedMacFilterDataNotifier;

class MockMacFilterService extends Mock implements UspMacFilterService {}

/// The session's filter pinned, counting its builds: a read back after a
/// write would rebuild it.
class CountingMacFilterDataNotifier extends FixedMacFilterDataNotifier {
  CountingMacFilterDataNotifier(super.fixedData);

  int builds = 0;

  @override
  Future<MacFilterData> build() {
    builds++;
    return super.build();
  }
}

class CountingMutationLock extends UspMutationLock {
  int acquisitions = 0;

  @override
  Future<T> withLock<T>(
    Future<T> Function() action, {
    Duration timeout = UspMutationLock.defaultTimeout,
  }) {
    acquisitions++;
    return super.withLock(action, timeout: timeout);
  }
}

/// Block, Unblock and the Instant Privacy switch from Live (#2180): written
/// under the lock, and what each leaves goes to the session's filter, the one
/// copy every surface reads (2026-12-29).
void main() {
  const phone = 'AA:BB:CC:DD:EE:01';
  const off = MacFilterData(mode: MacFilterMode.disabled, macs: []);

  late MockMacFilterService writer;
  late CountingMutationLock lock;
  late CountingMacFilterDataNotifier l1;

  setUpAll(() => registerFallbackValue(MacFilterBlockAction.block));

  setUp(() {
    writer = MockMacFilterService();
    lock = CountingMutationLock();
    l1 = CountingMacFilterDataNotifier(off);
  });

  ProviderContainer containerWith() {
    final container = ProviderContainer(overrides: [
      uspMacFilterServiceProvider.overrideWithValue(writer),
      uspMutationLockProvider.overrideWithValue(lock),
      macFilterDataProvider.overrideWith(() => l1),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  test(
      'a Block writes under the lock and puts what it left in the session\'s '
      'filter, reading nothing back', () async {
    const after = MacFilterData(mode: MacFilterMode.deny, macs: [phone]);
    when(() => writer.applyBlock(any(), any())).thenAnswer((_) async => after);
    final container = containerWith();
    await container.read(macFilterDataProvider.future);

    await container
        .read(macFilterActionsProvider.notifier)
        .apply(phone, MacFilterBlockAction.block);

    verify(() => writer.applyBlock(phone, MacFilterBlockAction.block))
        .called(1);
    expect(lock.acquisitions, 1);
    expect(container.read(macFilterDataProvider).valueOrNull, after);
    expect(l1.builds, 1, reason: 'no read back, which would rebuild it');
  });

  test('Instant Privacy switched does the same', () async {
    const after = MacFilterData(mode: MacFilterMode.allow, macs: [phone]);
    when(() => writer.applyInstantPrivacy(
            on: any(named: 'on'), onlineWifiMacs: any(named: 'onlineWifiMacs')))
        .thenAnswer((_) async => after);
    final container = containerWith();
    await container.read(macFilterDataProvider.future);

    await container
        .read(macFilterActionsProvider.notifier)
        .setInstantPrivacy(on: true, onlineWifiMacs: const [phone]);

    verify(() =>
            writer.applyInstantPrivacy(on: true, onlineWifiMacs: const [phone]))
        .called(1);
    expect(lock.acquisitions, 1);
    expect(container.read(macFilterDataProvider).valueOrNull, after);
  });

  test('a write that fails leaves the session\'s filter as it was', () async {
    when(() => writer.applyBlock(any(), any()))
        .thenAnswer((_) async => throw const UnexpectedError());
    final container = containerWith();
    await container.read(macFilterDataProvider.future);

    await expectLater(
        container
            .read(macFilterActionsProvider.notifier)
            .apply(phone, MacFilterBlockAction.block),
        throwsA(isA<ServiceError>()));
    expect(container.read(macFilterDataProvider).valueOrNull, off);
  });
}
