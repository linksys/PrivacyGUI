import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_state.dart';

import '../../../mocks/test_data/node_light_test_data.dart';

void main() {
  final nodeA = NodeLightTestData.target(
      NodeLightTestData.agentMac, NodeLightTestData.agentDataElements);
  final nodeB = NodeLightTestData.target(NodeLightTestData.secondAgentMac,
      NodeLightTestData.secondAgentDataElements);

  group('isBlinking', () {
    test('only for the node whose countdown runs', () {
      final state = NodeBlinkState(blinking: nodeA, secondsLeft: 12);

      expect(state.isBlinking(nodeA), isTrue);
      expect(state.isBlinking(nodeB), isFalse);
    });

    test('not once the countdown is at 0', () {
      expect(NodeBlinkState(blinking: nodeA).isBlinking(nodeA), isFalse);
    });

    test('a node built again from the same values is the same node', () {
      final state = NodeBlinkState(blinking: nodeA, secondsLeft: 3);

      expect(
          state.isBlinking(NodeLightTestData.target(
              NodeLightTestData.agentMac, NodeLightTestData.agentDataElements)),
          isTrue);
    });
  });

  group('isBusy', () {
    test('while a write is in flight for any node', () {
      expect(NodeBlinkState(pending: nodeB).isBusy, isTrue);
      expect(const NodeBlinkState().isBusy, isFalse);
    });
  });

  test('equal states compare equal', () {
    expect(
      NodeBlinkState(blinking: nodeA, secondsLeft: 4, pending: nodeA),
      NodeBlinkState(blinking: nodeA, secondsLeft: 4, pending: nodeA),
    );
    expect(
      NodeBlinkState(pending: nodeA, stopping: true),
      isNot(NodeBlinkState(pending: nodeA)),
    );
  });
}
