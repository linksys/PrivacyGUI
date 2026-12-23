import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/_shared/models/port_forwarding_rule_ui_model.dart';

/// rowIdentifierKey replaced ruleIdentifierKey's path fallback for rows
/// identified by a RowId (#2168). E2E identifiers are built from it, so for
/// the same row it has to give the same key. Each expected key below is what
/// the path version answered for the same name and path, captured from it
/// before its path parameter was removed.
void main() {
  const cases = <(String, String?, String)>[
    ('', null, 'unnamed'),
    ('', 'Device.NAT.PortMapping.7.', '7'),
    ('', 'Device.NAT.PortMapping.7', '7'),
    ('', 'Device.NAT.PortMapping.', 'unnamed'),
    ('', '', 'unnamed'),
    ('   ', null, 'unnamed'),
    ('   ', 'Device.NAT.PortMapping.7.', '7'),
    ('   ', 'Device.NAT.PortMapping.7', '7'),
    ('   ', 'Device.NAT.PortMapping.', 'unnamed'),
    ('   ', '', 'unnamed'),
    ('My Rule', null, 'my-rule'),
    ('My Rule', 'Device.NAT.PortMapping.7.', 'my-rule'),
    ('My Rule', 'Device.NAT.PortMapping.7', 'my-rule'),
    ('My Rule', 'Device.NAT.PortMapping.', 'my-rule'),
    ('My Rule', '', 'my-rule'),
    ('AA:BB:CC:DD:EE:FF', null, 'aa-bb-cc-dd-ee-ff'),
    ('AA:BB:CC:DD:EE:FF', 'Device.NAT.PortMapping.7.', 'aa-bb-cc-dd-ee-ff'),
    ('AA:BB:CC:DD:EE:FF', 'Device.NAT.PortMapping.7', 'aa-bb-cc-dd-ee-ff'),
    ('AA:BB:CC:DD:EE:FF', 'Device.NAT.PortMapping.', 'aa-bb-cc-dd-ee-ff'),
    ('AA:BB:CC:DD:EE:FF', '', 'aa-bb-cc-dd-ee-ff'),
    ('---', null, 'unnamed'),
    ('---', 'Device.NAT.PortMapping.7.', '7'),
    ('---', 'Device.NAT.PortMapping.7', '7'),
    ('---', 'Device.NAT.PortMapping.', 'unnamed'),
    ('---', '', 'unnamed'),
  ];

  for (final (name, path, key) in cases) {
    test('name "$name", path $path', () {
      expect(rowIdentifierKey(name, uspRowIdOrNull(path)), key);
    });
  }
}
