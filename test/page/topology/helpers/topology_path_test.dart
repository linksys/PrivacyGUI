import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/topology/helpers/topology_path.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The ids lit when an item is picked on the Live dashboard (#2145): the way
/// down to it from the router, and what hangs off it.
void main() {
  // router
  // ├── node-1
  // │   ├── node-2
  // │   │   └── phone
  // │   └── laptop
  // └── node-3
  //     └── tv
  const graph = GraphData(
    nodes: [
      GraphNode(id: 'router', name: 'Router'),
      GraphNode(id: 'node-1', name: 'Node 1', parentId: 'router'),
      GraphNode(id: 'node-2', name: 'Node 2', parentId: 'node-1'),
      GraphNode(id: 'phone', name: 'Phone', parentId: 'node-2'),
      GraphNode(id: 'laptop', name: 'Laptop', parentId: 'node-1'),
      GraphNode(id: 'node-3', name: 'Node 3', parentId: 'router'),
      GraphNode(id: 'tv', name: 'TV', parentId: 'node-3'),
    ],
    edges: [],
  );

  test('a device lights the way down to it from the router', () {
    expect(
      topologyPathIds(graph, 'phone'),
      {'router', 'node-1', 'node-2', 'phone'},
    );
  });

  test('a node also lights everything that hangs off it', () {
    expect(
      topologyPathIds(graph, 'node-1'),
      {'router', 'node-1', 'node-2', 'phone', 'laptop'},
    );
  });

  test('an id the graph does not have lights nothing', () {
    // Empty is what `TopologyController.highlight` reads as "no emphasis".
    // A set holding only the unknown id would dim every node on the map.
    expect(topologyPathIds(graph, 'gone'), isEmpty);
  });

  test('parents that loop back on themselves still end', () {
    const loop = GraphData(
      nodes: [
        GraphNode(id: 'a', name: 'A', parentId: 'b'),
        GraphNode(id: 'b', name: 'B', parentId: 'a'),
      ],
      edges: [],
    );

    expect(topologyPathIds(loop, 'a'), {'a', 'b'});
  });
}
