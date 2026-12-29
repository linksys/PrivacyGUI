import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/topology/helpers/node_identifier.dart';

/// The row hook is keyed by the node's MAC, not its position (Article XVI).
void main() {
  test('is the MAC, lower case, colons as dashes', () {
    expect(nodeResetCleanupRowIdentifier('AA:BB:CC:DD:EE:0A'),
        'node-reset-cleanup-row-aa-bb-cc-dd-ee-0a');
  });

  test('is the same for the same node whatever its case', () {
    expect(nodeResetCleanupRowIdentifier('aa:bb:cc:dd:ee:0a'),
        nodeResetCleanupRowIdentifier('AA:BB:CC:DD:EE:0A'));
  });
}
