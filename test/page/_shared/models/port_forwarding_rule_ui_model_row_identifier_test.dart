import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/_shared/models/port_forwarding_rule_ui_model.dart';

/// rowIdentifierKey replaces ruleIdentifierKey for rows identified by a RowId
/// (#2168). E2E identifiers are built from it, so for the same row it has to
/// give the same key. The path version is the oracle: two production
/// functions are compared, and neither is copied here.
void main() {
  const names = ['', '   ', 'My Rule', 'AA:BB:CC:DD:EE:FF', '---'];
  const paths = <String?>[
    null,
    'Device.NAT.PortMapping.7.',
    'Device.NAT.PortMapping.7',
    'Device.NAT.PortMapping.',
    '',
  ];

  for (final name in names) {
    for (final path in paths) {
      test('name "$name", path $path', () {
        expect(rowIdentifierKey(name, uspRowIdOrNull(path)),
            ruleIdentifierKey(name, path));
      });
    }
  }
}
