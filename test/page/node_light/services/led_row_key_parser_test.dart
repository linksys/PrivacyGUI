import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/services/led_row_key_parser.dart';

import '../../../mocks/test_data/node_light_test_data.dart';

/// Moved from node_light_ui_model_test with parseLedRowKey (was
/// `LedRowKey.parse`, #2168). The cases and their expected values are the same.
void main() {
  const de = NodeLightTestData.dataElementsDevice;

  group('LedRowKey.parse', () {
    test('reads the AL-MAC from Alias and the DataElements path from Name', () {
      final key = parseLedRowKey(
        alias: 'cpe-02:00:00:00:00:03-Identified_LED',
        name: '${de}3-Identified_LED',
      );

      expect(
          key,
          LedRowKey(
            kind: LedRowKind.identify,
            alMac: '02:00:00:00:00:03',
            dataElementsRow: uspRowId('${de}3.'),
          ));
    });

    test('upper-cases the AL-MAC', () {
      final key = parseLedRowKey(
        alias: 'cpe-0a:bc:00:00:00:03-Identified_LED',
        name: '${de}3-Identified_LED',
      );

      expect(key?.alMac, '0A:BC:00:00:00:03');
    });

    test('tells the night mode row by its suffix', () {
      final key = parseLedRowKey(
        alias: 'cpe-02:00:00:00:00:01-night_mode_LED',
        name: '${de}1-night_mode_LED',
      );

      expect(key?.kind, LedRowKind.nightMode);
      expect(key?.alMac, '02:00:00:00:00:01');
    });

    test('keeps the Name path when the Alias does not parse', () {
      final key = parseLedRowKey(
        alias: 'cpe-not-a-mac-Identified_LED',
        name: '${de}4-Identified_LED',
      );

      expect(key?.kind, LedRowKind.identify);
      expect(key?.alMac, isNull);
      expect(key?.dataElementsRow?.serviceValue, '${de}4.');
    });

    test('keeps the Alias MAC when the Name does not parse', () {
      final key = parseLedRowKey(
        alias: 'cpe-02:00:00:00:00:03-Identified_LED',
        name: 'Identified_LED',
      );

      expect(key?.alMac, '02:00:00:00:00:03');
      expect(key?.dataElementsRow?.serviceValue, isNull);
    });

    test('is null for a row that names no node light', () {
      expect(parseLedRowKey(alias: 'cpe-power', name: 'Power_LED'), isNull);
      expect(parseLedRowKey(alias: '', name: ''), isNull);
    });
  });

  test('a key parsed from Name matches a node whose row has no trailing dot',
      () {
    // Before #2168 the target and the key each normalised the path to its
    // trailing dot and compared Strings; now RowId equality does the same.
    // A node with no AL-MAC (a GATEWAY placeholder) falls to this path.
    final node = SlaveNode(
      deviceId: 'GATEWAY',
      rowId: uspRowId('${de}3'),
      model: 'M60',
      manufacturer: 'Linksys',
      serialNumber: '',
      softwareVersion: '',
      backhaul: const BackhaulInfo(),
    );
    final key =
        parseLedRowKey(alias: 'not-an-alias', name: '${de}3-Identified_LED');

    expect(key?.matches(NodeLightTarget.of(node)), isTrue);
    expect(
        parseLedRowKey(alias: 'not-an-alias', name: '${de}4-Identified_LED')
            ?.matches(NodeLightTarget.of(node)),
        isFalse);
  });
}
