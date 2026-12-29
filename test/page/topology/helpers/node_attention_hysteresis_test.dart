import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/topology/helpers/node_attention.dart';

/// A node on a weak backhaul enters "needs attention" at the grading's poor
/// threshold (-78 dBm) and leaves only a margin above it, so a reading that
/// hovers at the threshold does not flip its state on every refresh (review
/// finding 8).
void main() {
  SlaveNode node(int? rssi,
          {String id = 'node', String link = 'Wi-Fi', bool online = true}) =>
      SlaveNode(
        deviceId: id,
        dataElementsId: online ? '$id-de' : null,
        model: 'MX2000',
        connectedClients: const [],
        backhaul: BackhaulInfo(linkType: link, signalStrength: rssi),
      );

  Set<String> next(int? rssi, Set<String> previous) =>
      nextNodeAttention([node(rssi)], previous);

  test('enters at the poor threshold, as nodeNeedsAttention does', () {
    expect(next(-79, const {}), {'node'});
    expect(next(-77, const {}), isEmpty);
  });

  test('once in, a reading just above the threshold keeps it in', () {
    expect(next(-77, {'node'}), {'node'});
    expect(next(-76, {'node'}), {'node'});
  });

  test('it leaves only a margin above the threshold', () {
    expect(next(-75, {'node'}), isEmpty);
    expect(next(-60, {'node'}), isEmpty);
  });

  test('a reading hovering at the threshold no longer flips it', () {
    var state = const <String>{};
    final seen = <bool>[];
    for (final rssi in [-79, -77, -79, -77, -79, -77]) {
      state = next(rssi, state);
      seen.add(state.contains('node'));
    }
    expect(seen, everyElement(isTrue));
  });

  test('a wired backhaul never needs attention, whatever came before', () {
    expect(nextNodeAttention([node(-90, link: 'Ethernet')], {'node'}), isEmpty);
  });

  test('no reading takes the plain rule, with nothing to hold it', () {
    expect(next(null, {'node'}), isEmpty);
    expect(next(0, {'node'}), isEmpty);
  });

  test('each node is held on its own', () {
    expect(
      nextNodeAttention([node(-77, id: 'a'), node(-77, id: 'b')], {'a'}),
      {'a'},
    );
  });
}
