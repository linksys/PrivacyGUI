import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/_shared/models/port_forwarding_rule_ui_model.dart';

/// The TR-181 rules [uspRowId] puts into a `RowId` (#2168 2.0).
void main() {
  group('equality', () {
    test('a path with and without its trailing dot is one row', () {
      // The Wi-Fi tables refer to each other in both spellings, and the join
      // in the Wi-Fi providers normalised them with ensureTrailingDot.
      expect(uspRowId('Device.WiFi.Radio.1'), uspRowId('Device.WiFi.Radio.1.'));
      expect(uspRowId('Device.WiFi.Radio.1').hashCode,
          uspRowId('Device.WiFi.Radio.1.').hashCode);
    });

    test('different rows are not equal', () {
      expect(uspRowId('Device.WiFi.Radio.1.'),
          isNot(uspRowId('Device.WiFi.Radio.2.')));
      expect(uspRowId('Device.WiFi.SSID.1.'),
          isNot(uspRowId('Device.WiFi.Radio.1.')));
    });
  });

  test('keeps the path exactly as given, for the service to write back', () {
    expect(uspRowId('Device.DynamicDNS.Server.3').serviceValue,
        'Device.DynamicDNS.Server.3');
    expect(uspRowId('Device.NAT.PortMapping.7.').serviceValue,
        'Device.NAT.PortMapping.7.');
  });

  test('shortKey is what ruleIdentifierKey fell back to for the path', () {
    // The production function is the oracle, not a copy of its regex: with an
    // empty name, ruleIdentifierKey answers from the path alone.
    const paths = [
      'Device.NAT.PortMapping.7.',
      'Device.NAT.PortMapping.7',
      'Device.Routing.Router.1.IPv4Forwarding.12.',
      'Device.DynamicDNS.Server.3',
      'Device.Hosts.Host.',
      'Device.X_LINKSYS_Foo',
      '',
    ];
    for (final path in paths) {
      expect(uspRowId(path).shortKey ?? 'unnamed', ruleIdentifierKey('', path),
          reason: path);
    }
  });

  test('uspRowIdOrNull keeps "no row yet" as null', () {
    expect(uspRowIdOrNull(null), isNull);
    expect(uspRowIdOrNull('Device.X.1.'), uspRowId('Device.X.1.'));
  });
}
