import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_in_force_notifier.dart';
import 'package:privacy_gui/page/mac_filter/services/mac_filter_service.dart';
import 'package:privacy_gui/page/mac_filter/services/usp_mac_filter_data_service.dart';

import '../../../mocks/provider_overrides/mock_mac_filter.dart';

class MockMacFilterDataService extends Mock
    implements UspMacFilterDataService {}

class MockMacFilterService extends Mock implements UspMacFilterService {}

/// The session's filter pinned, counting its reads.
class CountingMacFilterDataNotifier extends FixedMacFilterDataNotifier {
  CountingMacFilterDataNotifier(super.fixedData, this.onBuild);

  final void Function() onBuild;

  @override
  Future<MacFilterData> build() {
    onBuild();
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

/// The MAC filter as a surface that shows the list holds it (#2180): Live's
/// map, and the device list's Blocked status.
void main() {
  const phone = 'AA:BB:CC:DD:EE:01';
  const deny = MacFilterData(mode: MacFilterMode.deny, macs: [phone]);
  const off = MacFilterData(mode: MacFilterMode.disabled, macs: []);

  late MockMacFilterDataService reader;
  late MockMacFilterService writer;
  late CountingMutationLock lock;
  late CountingMacFilterDataNotifier l1;
  late int l1Builds;

  setUpAll(() => registerFallbackValue(MacFilterBlockAction.block));

  setUp(() {
    reader = MockMacFilterDataService();
    writer = MockMacFilterService();
    lock = CountingMutationLock();
    l1 = CountingMacFilterDataNotifier(off, () => l1Builds++);
    l1Builds = 0;
    when(() => reader.fetch(fresh: any(named: 'fresh')))
        .thenAnswer((_) async => deny);
  });

  ProviderContainer containerWith({bool supported = true}) {
    final container = ProviderContainer(overrides: [
      uspMacFilterDataServiceProvider.overrideWithValue(reader),
      uspMacFilterServiceProvider.overrideWithValue(writer),
      uspMutationLockProvider.overrideWithValue(lock),
      macFilterDataProvider.overrideWith(() => l1),
      deviceCapabilitiesProvider.overrideWithValue(DeviceCapabilities(
          supported ? const {DeviceCapability.wifiMacFilter} : const {})),
    ]);
    addTearDown(container.dispose);
    // Kept alive, as a surface watching it would.
    container.listen(macFilterInForceProvider, (_, __) {});
    return container;
  }

  test('reads the list as the router holds it, past the GET cache', () async {
    final container = containerWith();

    expect(await container.read(macFilterInForceProvider.future), deny);
    verify(() => reader.fetch(fresh: true)).called(1);
  });

  test('without the feature reads nothing, and nothing is in force', () async {
    final container = containerWith(supported: false);

    expect(await container.read(macFilterInForceProvider.future), off);
    verifyNever(() => reader.fetch(fresh: any(named: 'fresh')));
  });

  test('a Block writes under the mutation lock, and keeps what it wrote',
      () async {
    const after = MacFilterData(
        mode: MacFilterMode.deny, macs: [phone, 'AA:BB:CC:DD:EE:02']);
    when(() => writer.applyBlock(any(), any())).thenAnswer((_) async => after);
    final container = containerWith();
    await container.read(macFilterInForceProvider.future);

    await container
        .read(macFilterInForceProvider.notifier)
        .apply('AA:BB:CC:DD:EE:02', MacFilterBlockAction.block);

    verify(() =>
            writer.applyBlock('AA:BB:CC:DD:EE:02', MacFilterBlockAction.block))
        .called(1);
    expect(lock.acquisitions, 1);
    expect(container.read(macFilterInForceProvider).valueOrNull, after);
  });

  test('a write has the session\'s filter read again, as a page\'s Save does',
      () async {
    when(() => writer.applyBlock(any(), any())).thenAnswer((_) async => off);
    final container = containerWith();
    await container.read(macFilterDataProvider.future);
    await container.read(macFilterInForceProvider.future);
    final before = l1Builds;

    await container
        .read(macFilterInForceProvider.notifier)
        .apply(phone, MacFilterBlockAction.unblock);
    await container.read(macFilterDataProvider.future);

    expect(l1Builds, greaterThan(before));
  });

  // The protection popup's switch (#2180, decision 4) writes as a Block does.
  test(
      'Instant Privacy switched writes under the lock, keeps what it wrote, '
      'and has the session\'s filter read again', () async {
    const after = MacFilterData(mode: MacFilterMode.allow, macs: [phone]);
    when(() => writer.applyInstantPrivacy(
            on: any(named: 'on'), onlineWifiMacs: any(named: 'onlineWifiMacs')))
        .thenAnswer((_) async => after);
    final container = containerWith();
    await container.read(macFilterDataProvider.future);
    await container.read(macFilterInForceProvider.future);
    final before = l1Builds;

    await container
        .read(macFilterInForceProvider.notifier)
        .setInstantPrivacy(on: true, onlineWifiMacs: const [phone]);
    await container.read(macFilterDataProvider.future);

    verify(() =>
            writer.applyInstantPrivacy(on: true, onlineWifiMacs: const [phone]))
        .called(1);
    expect(lock.acquisitions, 1);
    expect(container.read(macFilterInForceProvider).valueOrNull, after);
    expect(l1Builds, greaterThan(before));
  });

  test('a change of the mode the router pushes reads the list again', () async {
    final container = containerWith();
    await container.read(macFilterInForceProvider.future);

    l1.push(const MacFilterData(mode: MacFilterMode.allow, macs: []));
    await container.read(macFilterInForceProvider.future);

    verify(() => reader.fetch(fresh: true)).called(2);
  });
}
