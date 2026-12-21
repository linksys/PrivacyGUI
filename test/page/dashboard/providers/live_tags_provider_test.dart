import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/system_info_ui_model.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/live_tags_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../mocks/provider_overrides/mock_topology.dart';

/// The user's own tags on Live (#2153): kept in this browser, per router.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// A fresh app on the router with [serial], as a reload or a later visit is.
  Future<ProviderContainer> openOn(String? serial) async {
    final container = ProviderContainer(overrides: [
      systemInfoDataProvider.overrideWith(
          () => FixedSystemInfoDataNotifierForTopology(SystemInfoData(
                  model: SystemInfoUIModel(
                manufacturer: 'Linksys',
                modelName: 'MR7500',
                serialNumber: serial ?? '',
                hardwareVersion: '1',
                softwareVersion: '2.0.0',
                uptime: 0,
                totalMemory: 0,
                freeMemory: 0,
                cpuUsage: 0,
              )))),
    ]);
    addTearDown(container.dispose);
    // Listened, as Live's widgets watch it: Riverpod pauses an unlistened
    // provider's dependencies, and the load would wait on them for ever.
    container.listen(liveTagsProvider, (_, __) {});
    await container.read(liveTagsProvider.future);
    return container;
  }

  LiveTagsNotifier tags(ProviderContainer c) =>
      c.read(liveTagsProvider.notifier);
  LiveTagsState state(ProviderContainer c) =>
      c.read(liveTagsProvider).requireValue;

  test('a tag is made, named and given to a device', () async {
    final c = await openOn('SN-A');

    final kids = await tags(c).create('Kids');
    await tags(c).assign(kids!, 'aa:bb:cc:dd:ee:01');

    expect(state(c).tags.single.name, 'Kids');
    expect(state(c).devicesOf(kids), {'AA:BB:CC:DD:EE:01'},
        reason: 'a MAC is kept in one spelling');
    expect(state(c).tagsOf('AA:BB:CC:DD:EE:01'), {kids});
  });

  test('a tag survives a reload', () async {
    final first = await openOn('SN-A');
    final kids = await tags(first).create('Kids');
    await tags(first).assign(kids!, 'AA:BB:CC:DD:EE:01');

    final again = await openOn('SN-A');

    expect(state(again).tags.map((t) => t.name), ['Kids']);
    expect(state(again).devicesOf(kids), {'AA:BB:CC:DD:EE:01'});
  });

  test('another router has none of them, and the first keeps its own',
      () async {
    final a = await openOn('SN-A');
    await tags(a).create('Kids');

    final b = await openOn('SN-B');
    expect(state(b).tags, isEmpty);
    await tags(b).create('Office');

    final backOnA = await openOn('SN-A');
    expect(state(backOnA).tags.map((t) => t.name), ['Kids']);
  });

  test('with no serial number to key them by, nothing is kept', () async {
    final unknown = await openOn(null);
    expect(await tags(unknown).create('Kids'), isNull);
    expect(state(unknown).tags, isEmpty);
  });

  test('a name is trimmed, and an empty or repeated one is refused', () async {
    final c = await openOn('SN-A');

    expect(await tags(c).create('  Kids '), isNotNull);
    expect(await tags(c).create('   '), isNull);
    expect(await tags(c).create('kids'), isNull,
        reason: 'two tags read the same to the user');
    expect(state(c).tags.map((t) => t.name), ['Kids']);
  });

  test('a tag is renamed, and deleting it takes it off every device', () async {
    final c = await openOn('SN-A');
    final kids = (await tags(c).create('Kids'))!;
    await tags(c).assign(kids, 'AA:BB:CC:DD:EE:01');

    await tags(c).rename(kids, 'Children');
    expect(state(c).tags.single.name, 'Children');

    await tags(c).delete(kids);
    expect(state(c).tags, isEmpty);
    expect(state(c).tagsOf('AA:BB:CC:DD:EE:01'), isEmpty);
  });

  test('a device is taken off a tag, and keeps its others', () async {
    final c = await openOn('SN-A');
    final kids = (await tags(c).create('Kids'))!;
    final games = (await tags(c).create('Games'))!;
    await tags(c).assign(kids, 'AA:BB:CC:DD:EE:01');
    await tags(c).assign(games, 'AA:BB:CC:DD:EE:01');

    await tags(c).unassign(kids, 'AA:BB:CC:DD:EE:01');

    expect(state(c).tagsOf('AA:BB:CC:DD:EE:01'), {games});
  });

  test('the mark that is on is kept per router too', () async {
    final a = await openOn('SN-A');
    await tags(a).setActiveMark('weakSignal');

    expect(state(await openOn('SN-A')).activeMark, 'weakSignal');
    expect(state(await openOn('SN-B')).activeMark, isNull);
  });
}
