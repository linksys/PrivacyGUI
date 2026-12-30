import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/topology/helpers/topology_node_menu.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Where the topology offers "Add nodes" (#879): on the controller, and only
/// when the router and the mode offer the flow. And each mesh node's Reboot /
/// Factory Reset (#876), from the actions the caller says it offers. And
/// Remove node on an offline node whose record can be removed (#2117).
///
/// The "where" and "whether" groups give a node no node actions, so they read
/// Add nodes alone.
void main() {
  GraphNode node(String? slot) =>
      GraphNode(id: 'n', name: 'n', styleSlot: slot);

  List<AppPopupMenuItem<String>>? menuOn(
    String? slot, {
    bool can = true,
    Set<NodeAction> actions = const {},
    bool canRemove = false,
  }) =>
      topologyNodeMenu(
        node(slot),
        canAddNodes: can,
        addNodesLabel: 'Add nodes',
        nodeActions: actions,
        rebootLabel: 'Reboot',
        factoryResetLabel: 'Factory Reset',
        canRemove: canRemove,
        removeLabel: 'Remove node',
      );

  group('topologyNodeMenu - where', () {
    test('the controller offers Add nodes', () {
      final menu = menuOn(TopologySlots.master);

      expect(menu, hasLength(1));
      expect(menu!.single.value, kTopologyMenuAddNodes);
      expect(menu.single.label, 'Add nodes');
      expect(menu.single.identifier, kTopologyNodeAddNodesIdentifier);
    });

    test('an agent never offers Add nodes', () {
      // Onboarding runs from the controller's own Bluetooth, and an agent
      // refuses the request.
      expect(menuOn(TopologySlots.slave), isNull);
    });

    test('a device offers nothing', () {
      expect(menuOn(TopologySlots.device), isNull);
    });

    test('a node with no slot this app assigns offers nothing', () {
      expect(menuOn(null), isNull);
      expect(menuOn('tertiary'), isNull);
    });
  });

  group('topologyNodeMenu - whether', () {
    test('no Add nodes, even on the controller, when the flow is not offered',
        () {
      // No onboarding API on this firmware, or Remote Assistance.
      expect(menuOn(TopologySlots.master, can: false), isNull);
    });
  });

  // #876. What each node offers is the caller's (`nodeActionsOf`): the
  // router both, an agent what its X_LINKSYS_SupportedOperations lists.
  group('topologyNodeMenu - node actions (#876)', () {
    const both = {NodeAction.reboot, NodeAction.factoryReset};

    test('the controller lists Add nodes, then Reboot, then Factory Reset', () {
      final menu = menuOn(TopologySlots.master, actions: both);

      expect(menu!.last.isDestructive, isTrue,
          reason: 'Factory Reset is drawn as the destructive item');
      expect(menu.where((i) => i.isDestructive), hasLength(1));

      expect(menu.map((i) => i.value), [
        kTopologyMenuAddNodes,
        kTopologyMenuReboot,
        kTopologyMenuFactoryReset,
      ]);
      expect(
          menu.map((i) => i.label), ['Add nodes', 'Reboot', 'Factory Reset']);
    });

    test('the controller keeps its node actions when Add nodes is not offered',
        () {
      final menu = menuOn(TopologySlots.master, can: false, actions: both);

      expect(menu!.map((i) => i.value),
          [kTopologyMenuReboot, kTopologyMenuFactoryReset]);
    });

    test('an agent offers exactly the actions it lists', () {
      expect(
        menuOn(TopologySlots.slave, actions: {NodeAction.reboot})!
            .map((i) => i.value),
        [kTopologyMenuReboot],
      );
    });

    test('an agent that lists nothing has no menu', () {
      expect(menuOn(TopologySlots.slave), isNull);
    });

    test('a device has no menu whatever it is given', () {
      expect(menuOn(TopologySlots.device, actions: both), isNull);
    });

    test('the menu value names the action it runs', () {
      expect(topologyMenuNodeAction(kTopologyMenuReboot), NodeAction.reboot);
      expect(topologyMenuNodeAction(kTopologyMenuFactoryReset),
          NodeAction.factoryReset);
      expect(topologyMenuNodeAction(kTopologyMenuAddNodes), isNull);
    });
  });

  // #2117: an offline node offers no node action, which goes through
  // DataElements; what it offers is the removal of its record.
  group('topologyNodeMenu - Remove node', () {
    test('an offline node that can be removed offers Remove node', () {
      final menu = menuOn(TopologySlots.slave, canRemove: true);

      expect(menu, hasLength(1));
      expect(menu!.single.value, kTopologyMenuRemove);
      expect(menu.single.label, 'Remove node');
      expect(menu.single.isDestructive, isTrue);
      expect(menu.single.identifier, kTopologyNodeRemoveIdentifier);
    });

    test('a node that cannot be removed offers no Remove node', () {
      expect(menuOn(TopologySlots.slave), isNull);
    });

    test('a device offers no Remove node whatever it is given', () {
      expect(menuOn(TopologySlots.device, canRemove: true), isNull);
    });

    test('Remove node runs no node action', () {
      expect(topologyMenuNodeAction(kTopologyMenuRemove), isNull);
    });
  });

  group('topologyNodeMenu - the E2E hook', () {
    test('carries the prefix the E2E generator harvests', () {
      expect(kTopologyNodeAddNodesIdentifier, startsWith('topology-node-'));
      expect(kTopologyNodeRebootIdentifier, startsWith('topology-node-'));
      expect(kTopologyNodeFactoryResetIdentifier, startsWith('topology-node-'));
      expect(kTopologyNodeRemoveIdentifier, startsWith('topology-node-'));
    });

    test('each node action item carries its own hook', () {
      final menu = menuOn(TopologySlots.slave,
          actions: {NodeAction.reboot, NodeAction.factoryReset});

      expect(menu!.map((i) => i.identifier), [
        kTopologyNodeRebootIdentifier,
        kTopologyNodeFactoryResetIdentifier,
      ]);
    });
  });

  // #2117: while a reset cleanup runs, every item waits.
  group('topologyNodeMenu - enabled', () {
    List<AppPopupMenuItem<String>>? menu({required bool enabled}) =>
        topologyNodeMenu(
          node(TopologySlots.master),
          canAddNodes: true,
          addNodesLabel: 'Add nodes',
          nodeActions: NodeAction.values.toSet(),
          rebootLabel: 'Reboot',
          factoryResetLabel: 'Factory Reset',
          canRemove: true,
          removeLabel: 'Remove node',
          enabled: enabled,
        );

    test('every item is enabled by default', () {
      expect(menu(enabled: true)!.map((i) => i.enabled), everyElement(isTrue));
    });

    test('disabled, every item stays and is disabled, Add nodes included', () {
      final items = menu(enabled: false)!;
      expect(items.map((i) => i.value), [
        kTopologyMenuAddNodes,
        kTopologyMenuReboot,
        kTopologyMenuFactoryReset,
        kTopologyMenuRemove,
      ]);
      expect(items.map((i) => i.enabled), everyElement(isFalse));
    });
  });
}
