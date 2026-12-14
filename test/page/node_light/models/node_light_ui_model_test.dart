import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';

import '../../../mocks/test_data/node_light_test_data.dart';

void main() {
  const de = NodeLightTestData.dataElementsDevice;

  group('LedRowKey.parse', () {
    test('reads the AL-MAC from Alias and the DataElements path from Name', () {
      final key = LedRowKey.parse(
        alias: 'cpe-02:00:00:00:00:03-Identified_LED',
        name: '${de}3-Identified_LED',
      );

      expect(
          key,
          const LedRowKey(
            kind: LedRowKind.identify,
            alMac: '02:00:00:00:00:03',
            dataElementsPath: '${de}3.',
          ));
    });

    test('upper-cases the AL-MAC', () {
      final key = LedRowKey.parse(
        alias: 'cpe-0a:bc:00:00:00:03-Identified_LED',
        name: '${de}3-Identified_LED',
      );

      expect(key?.alMac, '0A:BC:00:00:00:03');
    });

    test('tells the night mode row by its suffix', () {
      final key = LedRowKey.parse(
        alias: 'cpe-02:00:00:00:00:01-night_mode_LED',
        name: '${de}1-night_mode_LED',
      );

      expect(key?.kind, LedRowKind.nightMode);
      expect(key?.alMac, '02:00:00:00:00:01');
    });

    test('keeps the Name path when the Alias does not parse', () {
      final key = LedRowKey.parse(
        alias: 'cpe-not-a-mac-Identified_LED',
        name: '${de}4-Identified_LED',
      );

      expect(key?.kind, LedRowKind.identify);
      expect(key?.alMac, isNull);
      expect(key?.dataElementsPath, '${de}4.');
    });

    test('keeps the Alias MAC when the Name does not parse', () {
      final key = LedRowKey.parse(
        alias: 'cpe-02:00:00:00:00:03-Identified_LED',
        name: 'Identified_LED',
      );

      expect(key?.alMac, '02:00:00:00:00:03');
      expect(key?.dataElementsPath, isNull);
    });

    test('is null for a row that names no node light', () {
      expect(LedRowKey.parse(alias: 'cpe-power', name: 'Power_LED'), isNull);
      expect(LedRowKey.parse(alias: '', name: ''), isNull);
    });
  });

  group('LedRowKey.matches', () {
    test('matches by AL-MAC whatever the Name says', () {
      const key = LedRowKey(
        kind: LedRowKind.identify,
        alMac: '02:00:00:00:00:03',
        dataElementsPath: '${de}9.',
      );

      expect(key.matches(NodeLightTestData.target('02:00:00:00:00:03', 3)),
          isTrue);
    });

    test('a parsed MAC that differs is another node, even on its instance', () {
      const key = LedRowKey(
        kind: LedRowKind.identify,
        alMac: '02:00:00:00:00:04',
        dataElementsPath: '${de}3.',
      );

      expect(key.matches(NodeLightTestData.target('02:00:00:00:00:03', 3)),
          isFalse);
    });

    test('falls back to the DataElements path when the Alias did not parse',
        () {
      const key =
          LedRowKey(kind: LedRowKind.identify, dataElementsPath: '${de}3.');

      expect(key.matches(NodeLightTestData.target('02:00:00:00:00:03', 3)),
          isTrue);
      expect(key.matches(NodeLightTestData.target('02:00:00:00:00:03', 4)),
          isFalse);
    });

    test('a node known by no MAC is matched by its DataElements path', () {
      const key = LedRowKey(
        kind: LedRowKind.identify,
        alMac: '02:00:00:00:00:01',
        dataElementsPath: '${de}1.',
      );

      expect(key.matches(const NodeLightTarget(dataElementsPath: '${de}1.')),
          isTrue);
      expect(key.matches(const NodeLightTarget(dataElementsPath: '${de}2.')),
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
        instancePath: '${de}3',
        model: 'M60',
        manufacturer: 'Linksys',
        serialNumber: '',
        softwareVersion: '',
        backhaul: const BackhaulInfo(),
      );

      expect(
          NodeLightTarget.of(node),
          const NodeLightTarget(
            alMac: '02:AA:00:00:00:03',
            dataElementsPath: '${de}3.',
          ));
    });

    test('falls back to the device ID and keeps a path that has its dot', () {
      final node = MasterNode(
        deviceId: '02:00:00:00:00:01',
        instancePath: '${de}1.',
        model: 'M60',
        manufacturer: 'Linksys',
        serialNumber: '',
        softwareVersion: '',
      );

      expect(
          NodeLightTarget.of(node),
          const NodeLightTarget(
            alMac: '02:00:00:00:00:01',
            dataElementsPath: '${de}1.',
          ));
    });

    test('a device ID that is not a MAC gives no AL-MAC, and keeps the path',
        () {
      // The router before DataElements answered: the GATEWAY placeholder
      final node = MasterNode(
        deviceId: 'GATEWAY',
        instancePath: '${de}1.',
        model: 'M60',
      );

      expect(NodeLightTarget.of(node),
          const NodeLightTarget(dataElementsPath: '${de}1.'));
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

      expect(NodeLightTarget.of(node).dataElementsPath, isNull);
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
      expect(const NodeLightTarget(dataElementsPath: '${de}3.'),
          const NodeLightTarget(dataElementsPath: '${de}3.'));
      expect(const NodeLightTarget(dataElementsPath: '${de}3.'),
          isNot(const NodeLightTarget(dataElementsPath: '${de}4.')));
      expect(const NodeLightTarget(dataElementsPath: '${de}3.'),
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
