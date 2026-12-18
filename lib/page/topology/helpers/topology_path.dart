import 'package:ui_kit_library/ui_kit.dart';

/// The ids of [nodeId]'s path: every node from the root down to it, itself,
/// and everything that hangs off it (#2145).
///
/// What the Live dashboard lights when an item is picked, handed to
/// `TopologyController.highlight`. The way down answers "how does this reach
/// the Internet"; the subtree answers "what goes through it".
Set<String> topologyPathIds(GraphData topology, String nodeId) {
  final byId = {for (final node in topology.nodes) node.id: node};
  // Empty, not `{nodeId}`: an empty set is what the controller reads as "no
  // emphasis", and a set holding only an id the graph lacks would dim it all.
  if (!byId.containsKey(nodeId)) return const {};

  final ids = <String>{};
  // `add` returning false ends the walk on a parent already seen, so parents
  // that loop back on themselves cannot hang the build that asked.
  for (String? id = nodeId;
      id != null && byId.containsKey(id) && ids.add(id);
      id = byId[id]?.parentId) {}

  final children = <String, List<String>>{};
  for (final node in topology.nodes) {
    final parent = node.parentId;
    if (parent != null) (children[parent] ??= []).add(node.id);
  }
  final pending = [...?children[nodeId]];
  while (pending.isNotEmpty) {
    final id = pending.removeLast();
    if (ids.add(id)) pending.addAll(children[id] ?? const []);
  }
  return ids;
}
