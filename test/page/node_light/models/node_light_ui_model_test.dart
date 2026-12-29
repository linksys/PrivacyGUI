import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';

import '../../../mocks/test_data/node_light_test_data.dart';

void main() {
  const de = NodeLightTestData.dataElementsDevice;

  group('LedRowKey.matches', () {
    test('matches by AL-MAC whatever the Name says', () {
      final key = LedRowKey(
        kind: LedRowKind.identify,
        alMac: '02:00:00:00:00:03',
        dataElementsRow: uspRowId('${de}9.'),
      );

      expect(key.matches(NodeLightTestData.target('02:00:00:00:00:03', 3)),
          isTrue);
    });

    test('a parsed MAC that differs is another node, even on its instance', () {
      final key = LedRowKey(
        kind: LedRowKind.identify,
        alMac: '02:00:00:00:00:04',
        dataElementsRow: uspRowId('${de}3.'),
      );

      expect(key.matches(NodeLightTestData.target('02:00:00:00:00:03', 3)),
          isFalse);
    });

    test('falls back to the DataElements path when the Alias did not parse',
        () {
      final key = LedRowKey(
          kind: LedRowKind.identify, dataElementsRow: uspRowId('${de}3.'));

      expect(key.matches(NodeLightTestData.target('02:00:00:00:00:03', 3)),
          isTrue);
      expect(key.matches(NodeLightTestData.target('02:00:00:00:00:03', 4)),
          isFalse);
    });

    test('a node known by no MAC is matched by its DataElements path', () {
      final key = LedRowKey(
        kind: LedRowKind.identify,
        alMac: '02:00:00:00:00:01',
        dataElementsRow: uspRowId('${de}1.'),
      );

      expect(key.matches(NodeLightTarget(dataElementsRow: uspRowId('${de}1.'))),
          isTrue);
      expect(key.matches(NodeLightTarget(dataElementsRow: uspRowId('${de}2.'))),
          isFalse);
    });

    test('a key with neither matches nothing', () {
      const key = LedRowKey(kind: LedRowKind.identify);

      expect(key.matches(const NodeLightTarget()), isFalse);
    });
  });

  group('NodeLightTarget.of', () {
    test('takes the DataElements ID upper-cased, and adds the trailing dot',
        () {
      final node = SlaveNode(
        deviceId: '02:00:00:00:00:03',
        dataElementsId: '02:aa:00:00:00:03',
        rowId: uspRowId('${de}3'),
        model: 'M60',
        manufacturer: 'Linksys',
        serialNumber: '',
        softwareVersion: '',
        backhaul: const BackhaulInfo(),
      );

      expect(
          NodeLightTarget.of(node),
          NodeLightTarget(
            alMac: '02:AA:00:00:00:03',
            dataElementsRow: uspRowId('${de}3.'),
          ));
    });

    test('falls back to the device ID and keeps a path that has its dot', () {
      final node = MasterNode(
        deviceId: '02:00:00:00:00:01',
        rowId: uspRowId('${de}1.'),
        model: 'M60',
        manufacturer: 'Linksys',
        serialNumber: '',
        softwareVersion: '',
      );

      expect(
          NodeLightTarget.of(node),
          NodeLightTarget(
            alMac: '02:00:00:00:00:01',
            dataElementsRow: uspRowId('${de}1.'),
          ));
    });

    test('a device ID that is not a MAC gives no AL-MAC, and keeps the path',
        () {
      // The router before DataElements answered: the GATEWAY placeholder
      final node = MasterNode(
        deviceId: 'GATEWAY',
        rowId: uspRowId('${de}1.'),
        model: 'M60',
      );

      expect(NodeLightTarget.of(node),
          NodeLightTarget(dataElementsRow: uspRowId('${de}1.')));
    });

    test('a DataElements ID that is not a MAC falls back to the device ID', () {
      final node = MasterNode(
        deviceId: '02:00:00:00:00:01',
        dataElementsId: 'unknown',
        model: 'M60',
      );

      expect(NodeLightTarget.of(node).alMac, '02:00:00:00:00:01');
    });

    test('has no path for a node with none', () {
      final node = MasterNode(
        deviceId: '02:00:00:00:00:01',
        model: 'M60',
        manufacturer: 'Linksys',
        serialNumber: '',
        softwareVersion: '',
      );

      expect(NodeLightTarget.of(node).dataElementsRow, isNull);
    });
  });

  group('NodeLightTarget equality', () {
    test('the same AL-MAC is the same node whatever its DataElements path', () {
      // A node that rejoined during its blink, on a new Device.{i}
      expect(NodeLightTestData.target('02:00:00:00:00:03', 3),
          NodeLightTestData.target('02:00:00:00:00:03', 5));
    });

    test('different AL-MACs are different nodes on the same path', () {
      expect(NodeLightTestData.target('02:00:00:00:00:03', 3),
          isNot(NodeLightTestData.target('02:00:00:00:00:04', 3)));
    });

    test('without an AL-MAC the path decides', () {
      expect(NodeLightTarget(dataElementsRow: uspRowId('${de}3.')),
          NodeLightTarget(dataElementsRow: uspRowId('${de}3.')));
      expect(NodeLightTarget(dataElementsRow: uspRowId('${de}3.')),
          isNot(NodeLightTarget(dataElementsRow: uspRowId('${de}4.'))));
      expect(NodeLightTarget(dataElementsRow: uspRowId('${de}3.')),
          isNot(NodeLightTestData.target('02:00:00:00:00:03', 3)));
    });
  });

  group('NodeLightsUIModel', () {
    test('a node with an Identified_LED row can blink, one without cannot', () {
      final model = NodeLightTestData.uiModel();

      expect(
          model.canBlink(NodeLightTestData.target(
              NodeLightTestData.agentMac, NodeLightTestData.agentDataElements)),
          isTrue);
      expect(model.canBlink(NodeLightTestData.target('02:00:00:00:00:09', 9)),
          isFalse);
    });

    test('is supported with any row, and unsupported has none', () {
      expect(NodeLightTestData.uiModel().isSupported, isTrue);
      expect(const NodeLightsUIModel.unsupported().isSupported, isFalse);
      expect(
          const NodeLightsUIModel.unsupported()
              .canBlink(NodeLightTestData.target('02:00:00:00:00:01', 1)),
          isFalse);
    });
  });
}
