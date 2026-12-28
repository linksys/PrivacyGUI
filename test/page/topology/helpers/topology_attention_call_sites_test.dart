// A node in alert is held there until its backhaul reads 3 dB past the poor
// threshold (#2153), and the hold lives in `nodeAttentionProvider`, which each
// view hands to `UspTopologyBuilder.buildFromMeshNetwork` as `attention:`.
// The parameter is nullable — a test that builds a graph from one reading
// needs no provider — and null quietly falls back to the reading alone. So a
// view that forgets it still compiles, still draws alert nodes, and flips them
// on every borderline refresh, which no test of that view would notice.
//
// This scan is that test: every call in `lib/` passes `attention:`.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The calls this scan has to see, so a scan that sees none cannot pass:
/// the topology page, its dashboard card and Live (#2145, #2153).
const _knownCallers = {
  'lib/page/topology/views/usp_topology_view.dart',
  'lib/page/topology/cards/usp_network_topology_card.dart',
  'lib/page/dashboard/views/live/live_dashboard.dart',
};

/// The argument list of each `buildFromMeshNetwork(` call in [source], up to
/// its matching parenthesis. The declaration is not a call.
List<String> _calls(String source) {
  final calls = <String>[];
  for (final match in RegExp(r'buildFromMeshNetwork\(').allMatches(source)) {
    final before = source.substring(0, match.start);
    if (RegExp(r'GraphData\s+$').hasMatch(before)) continue;
    var depth = 1;
    var i = match.end;
    while (i < source.length && depth > 0) {
      final c = source[i];
      if (c == '(') depth++;
      if (c == ')') depth--;
      i++;
    }
    calls.add(source.substring(match.end, i - 1));
  }
  return calls;
}

void main() {
  test('every view passes the held attention to the topology builder', () {
    final callsByFile = <String, List<String>>{
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')))
        if (_calls(file.readAsStringSync()) case final calls
            when calls.isNotEmpty)
          file.path: calls,
    };

    expect(callsByFile.keys, containsAll(_knownCallers),
        reason: 'the scan has to see the three views that build the map');
    for (final MapEntry(key: path, value: calls) in callsByFile.entries) {
      for (final call in calls) {
        expect(call, contains('attention:'),
            reason: '$path builds the topology without `attention: '
                'ref.watch(nodeAttentionProvider)`, so its nodes in alert '
                'are not held across readings');
      }
    }
  });
}
