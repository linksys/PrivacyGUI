import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/node_restart_state.dart';

void main() {
  final before = DateTime.utc(2026, 12, 24, 7, 18, 36);

  NodeRestartNode node(String id, NodeRestartNodeStatus status) =>
      NodeRestartNode(
        deviceId: id,
        name: id,
        contactBefore: before,
        status: status,
      );

  group('NodeRestartNode', () {
    test('starts restarting', () {
      expect(
        NodeRestartNode(deviceId: 'A', name: 'A', contactBefore: before).status,
        NodeRestartNodeStatus.restarting,
      );
    });

    test('copyWith changes the status and keeps the rest', () {
      final back = node('A', NodeRestartNodeStatus.restarting)
          .copyWith(status: NodeRestartNodeStatus.back);

      expect(back, node('A', NodeRestartNodeStatus.back));
    });

    test('equal by value', () {
      expect(node('A', NodeRestartNodeStatus.back),
          node('A', NodeRestartNodeStatus.back));
      expect(node('A', NodeRestartNodeStatus.back),
          isNot(node('A', NodeRestartNodeStatus.notBack)));
    });
  });

  group('NodeRestartState', () {
    test('restarting lists the nodes not back yet', () {
      final state = NodeRestartState(
        phase: NodeRestartPhase.running,
        nodes: [
          node('A', NodeRestartNodeStatus.back),
          node('B', NodeRestartNodeStatus.restarting),
        ],
      );

      expect(state.restarting.map((n) => n.deviceId), ['B']);
    });

    test('allBack only once it is over with every node back', () {
      final nodes = [
        node('A', NodeRestartNodeStatus.back),
        node('B', NodeRestartNodeStatus.back),
      ];

      expect(
          NodeRestartState(phase: NodeRestartPhase.done, nodes: nodes).allBack,
          isTrue);
      expect(
          NodeRestartState(phase: NodeRestartPhase.running, nodes: nodes)
              .allBack,
          isFalse);
      expect(
          NodeRestartState(phase: NodeRestartPhase.done, nodes: [
            nodes.first,
            node('B', NodeRestartNodeStatus.notBack),
          ]).allBack,
          isFalse);
      expect(const NodeRestartState(phase: NodeRestartPhase.done).allBack,
          isFalse);
    });

    test('copyWith keeps what it is not given', () {
      final deadline = before.add(const Duration(minutes: 8));
      final state = NodeRestartState(
        phase: NodeRestartPhase.running,
        nodes: [node('A', NodeRestartNodeStatus.restarting)],
        deadline: deadline,
      );

      final done = state.copyWith(phase: NodeRestartPhase.done);

      expect(done.nodes, state.nodes);
      expect(done.deadline, deadline);
      expect(done.phase, NodeRestartPhase.done);
    });
  });
}
