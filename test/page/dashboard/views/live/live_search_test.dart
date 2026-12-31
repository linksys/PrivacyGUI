import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_search.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_api.dart';

import '../../../../mocks/live_topo_api_fake.dart';

/// Live's search as a component of the map's (#2153, #2145): what it asks of
/// [LiveTopoApi] as the query, the pointer and the pick change.
void main() {
  final phone = LiveTopoItem.device('AA:BB:CC:DD:EE:03');
  final laptop = LiveTopoItem.device('AA:BB:CC:DD:EE:04');
  const router = LiveTopoItem.router();

  LiveTopoEntry entry(LiveTopoItem item, String name) =>
      LiveTopoEntry(item: item, name: name, subtitle: '', key: name);

  /// Two devices the query `192.168` finds, under their IPs; one, `phone`,
  /// finds alone.
  final several = LiveTopoFound(
    entries: [entry(phone, 'Phone'), entry(laptop, 'Laptop')],
    best: laptop,
    lines: {phone: '192.168.1.103', laptop: '192.168.1.104'},
  );
  final one = LiveTopoFound(
      entries: [entry(phone, 'Phone')], best: phone, lines: const {});

  late FakeLiveTopoApi map;
  late ValueNotifier<String> query;
  late LiveSearch search;

  setUp(() {
    map = FakeLiveTopoApi()
      ..found['192.168'] = several
      ..found['phone'] = one;
    query = ValueNotifier('');
    search = LiveSearch(map, query);
  });

  tearDown(() {
    search.dispose();
    query.dispose();
  });

  test('no text, no highlight', () {
    expect(map.highlights, isEmpty);
    query.value = '   ';
    expect(map.held, isEmpty, reason: 'whitespace is no search');
  });

  test('several matches light, each with why it matched, and are listed', () {
    map.pick(router);

    query.value = '192.168';

    final lit = map.held.single;
    expect(lit.layer, LiveTopoLayer.active);
    expect(lit.items, {phone, laptop});
    expect(lit.lines, several.lines);
    expect(map.picked.value, isNull,
        reason: 'the list replaces the pick, whoever made it');
    expect(search.results.map((e) => e.item), [phone, laptop]);
  });

  test('one match is picked, and a wider query lets that pick go', () {
    query.value = 'phone';
    expect(map.picks, [phone]);
    expect(search.results, isEmpty, reason: 'nothing to list for one');

    query.value = 'nothing like it';
    expect(map.picked.value, isNull);
    expect(map.held.single.items, isEmpty,
        reason: 'a query that matches nothing lights nothing');
  });

  test('a cleared query lets go of its pick and of its highlight', () {
    query.value = 'phone';
    query.value = '';

    expect(map.picked.value, isNull);
    expect(map.held, isEmpty);
  });

  test('a pick made by someone else outlasts the query', () {
    query.value = 'phone';
    map.pick(laptop);

    query.value = '';
    expect(map.picked.value, laptop,
        reason: 'the search let go of its own pick only');
  });

  test('the result pointed at is the one lit, until the pointer leaves', () {
    query.value = '192.168';

    search.hover(laptop);
    expect(map.held.single.items, {laptop});
    expect(map.held.single.lines, {laptop: '192.168.1.104'});

    search.hover(null);
    expect(map.held.single.items, {phone, laptop});
  });

  test('Enter picks the shallowest match', () {
    query.value = '192.168';

    search.submit();
    expect(map.picks.last, laptop);
  });

  test(
      'a result tapped is picked, the list hidden, and no row pointed at '
      'when the list is back', () {
    query.value = '192.168';
    search.hover(phone);

    search.pickResult(phone);
    expect(map.picked.value, phone);
    expect(search.results, isEmpty);

    map.unpick();
    expect(search.results, hasLength(2));
    expect(map.held.single.items, {phone, laptop});
  });

  test('a new map is searched again', () {
    query.value = '192.168';
    map.found['192.168'] = one;

    map.items.value = [entry(phone, 'Phone')];
    expect(map.held.single.items, {phone});
  });

  test('gone, it lets go of its highlight', () {
    query.value = '192.168';
    final lit = map.held.single;

    search.dispose();
    search = LiveSearch(map, query);
    expect(lit.released, isTrue);
  });
}
