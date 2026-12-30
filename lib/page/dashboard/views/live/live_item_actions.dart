import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/dashboard/models/live_filter.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_rules.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_provider.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';
import 'package:privacy_gui/page/node_light/views/node_blink_control.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:privacy_gui/page/topology/providers/node_reset_cleanup_notifier.dart';
import 'package:privacy_gui/page/topology/views/node_action_flow.dart';
import 'package:privacy_gui/page/topology/views/topology_node_menus.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// What a pick's actions do, run from Live's own context: it outlives the
/// panel and the sheet, which a resize can take away between a confirmation
/// and its answer (review finding 6).
typedef LiveItemActionHandlers = ({
  void Function(NodeEntity node, NodeAction action) runNodeAction,
  void Function(SlaveNode node) removeNode,
  VoidCallback? addNodes,
  void Function(ClientDevice device, String name, MacFilterBlockAction action,
      MacFilterData filter) block,
});

/// A picked item's actions, in Live's top row in place of the dashboard's
/// while the pick lasts (Austin, 2026-12-29): on the map, an item's own menu
/// was small to hit, a device's most of all. Icon buttons, each named by its
/// tooltip, the ones that cannot be taken back in the error colour; each
/// confirms first, as it did from the map.
///
/// A mesh node: Add nodes on the router where it onboards them (#2017), its
/// light's Blink where the router lists one, Reboot and Factory Reset as the
/// node allows (#876), and Remove on an offline node whose record can go
/// (#2117). While a reset cleanup runs, each waits, as on the topology.
///
/// A device: Block or Unblock (#2180), on Wi‑Fi, where the firmware has the
/// filter, once the session's filter is read; a full list shows, disabled,
/// why there is no Block.
class LiveItemActions extends ConsumerWidget {
  const LiveItemActions({
    super.key,
    required this.node,
    required this.handlers,
  });

  final GraphNode node;
  final LiveItemActionHandlers handlers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final buttons = TopologySlots.isMeshNode(node)
        ? _nodeActions(context, ref)
        : _deviceActions(context, ref);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, button) in buttons.indexed) ...[
          if (index > 0) AppGap.xs(),
          button,
        ],
      ],
    );
  }

  List<Widget> _nodeActions(BuildContext context, WidgetRef ref) {
    final meshNetwork = ref.watch(devicesDataProvider).valueOrNull?.meshNetwork;
    final mesh = meshNetwork == null ? null : meshNodeOf(node, meshNetwork);
    if (mesh == null) return const [];
    final l = loc(context);
    final danger = Theme.of(context).colorScheme.error;
    final waiting =
        ref.watch(nodeResetCleanupProvider.select((s) => s.isRunning));
    final canBlink = ref
            .watch(nodeLightDataProvider)
            .valueOrNull
            ?.canBlink(NodeLightTarget.of(mesh)) ??
        false;
    final actions = nodeActionsOf(mesh);
    VoidCallback? unlessWaiting(VoidCallback action) => waiting ? null : action;
    return [
      if (mesh is MasterNode && handlers.addNodes != null)
        _action(
          icon: Icons.add,
          identifier: 'dashboard-live-action-add-nodes',
          tooltip: l.addNodes,
          onTap: unlessWaiting(handlers.addNodes!),
        ),
      if (canBlink) _LiveBlinkButton(node: mesh, enabled: !waiting),
      if (actions.contains(NodeAction.reboot))
        _action(
          icon: Icons.restart_alt,
          identifier: 'dashboard-live-action-reboot',
          tooltip: l.reboot,
          onTap: unlessWaiting(
              () => handlers.runNodeAction(mesh, NodeAction.reboot)),
        ),
      if (actions.contains(NodeAction.factoryReset))
        _action(
          icon: Icons.settings_backup_restore,
          identifier: 'dashboard-live-action-factory-reset',
          tooltip: l.factoryReset,
          color: danger,
          onTap: unlessWaiting(
              () => handlers.runNodeAction(mesh, NodeAction.factoryReset)),
        ),
      if (mesh case final SlaveNode slave when slave.canBeRemoved)
        _action(
          icon: Icons.delete_outline,
          identifier: 'dashboard-live-action-remove',
          tooltip: l.removeNode,
          color: danger,
          onTap: unlessWaiting(() => handlers.removeNode(slave)),
        ),
    ];
  }

  List<Widget> _deviceActions(BuildContext context, WidgetRef ref) {
    final mac = liveNodeMac(node);
    final device = mac == null
        ? null
        : (ref.watch(devicesDataProvider).valueOrNull?.clientDevices ??
                const <ClientDevice>[])
            .firstWhereOrNull((d) => d.mac.toUpperCase() == mac);
    // The session's filter, the one copy every surface reads (2026-12-29).
    final filter = ref.watch(macFilterDataProvider).valueOrNull;
    if (device == null || filter == null) return const [];
    final l = loc(context);
    final option = macFilterBlockOptionFor(
      mac: device.mac,
      wireless: device.connectionType == ConnectionType.wifi,
      filter: filter,
      supported: ref
          .watch(deviceCapabilitiesProvider)
          .has(DeviceCapability.wifiMacFilter),
    );
    void run(MacFilterBlockAction action) =>
        handlers.block(device, node.name, action, filter);
    return switch (option) {
      MacFilterBlockOption(action: MacFilterBlockAction.block) => [
          _action(
            icon: Icons.block,
            identifier: 'dashboard-live-mac-block',
            tooltip: l.macFilterBlock,
            color: Theme.of(context).colorScheme.error,
            onTap: () => run(MacFilterBlockAction.block),
          ),
        ],
      MacFilterBlockOption(action: MacFilterBlockAction.unblock) => [
          _action(
            icon: Icons.check_circle_outline,
            identifier: 'dashboard-live-mac-unblock',
            tooltip: l.macFilterUnblock,
            onTap: () => run(MacFilterBlockAction.unblock),
          ),
        ],
      MacFilterBlockOption(unavailable: MacFilterBlockUnavailable.listFull) => [
          _action(
            icon: Icons.block,
            identifier: 'dashboard-live-mac-full',
            tooltip: l.liveMacFilterListFull(MacFilterRules.maxAddresses),
            onTap: null,
          ),
        ],
      _ => const [],
    };
  }

  static Widget _action({
    required IconData icon,
    required String identifier,
    required String tooltip,
    required VoidCallback? onTap,
    Color? color,
  }) =>
      _named(
        tooltip,
        AppIconButton(
          icon: Icon(icon, color: onTap == null ? null : color),
          identifier: identifier,
          tooltip: tooltip,
          styleVariant: ButtonStyleVariant.text,
          onTap: onTap,
        ),
      );
}

/// [button], named by [name] under a pointer and on a long press: ui_kit's
/// AppIconButton keeps its `tooltip` for screen readers and draws nothing
/// (asked of the kit, 2026-12-30; this goes once it does). A disabled one is
/// named too, its reason often being the name.
///
/// The button keeps the tap, and its own semantics: the tooltip adds no
/// second label.
Widget _named(String name, Widget button) => AppTooltip(
      message: name,
      semanticLabel: '',
      enableTapToggle: false,
      child: button,
    );

/// Blink in the top row: one button that starts the node's light, and while
/// it blinks stops it, its tooltip saying how long is left (#1899).
class _LiveBlinkButton extends ConsumerWidget {
  const _LiveBlinkButton({required this.node, required this.enabled});

  final NodeEntity node;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = loc(context);
    final target = NodeLightTarget.of(node);
    final blink = ref.watch(nodeBlinkProvider);
    final blinking = blink.isBlinking(target);
    final name = blinking
        ? '${l.nodeBlinkStop} · ${l.nodeBlinkCountdown(blink.secondsLeft)}'
        : l.nodeBlinkLight;
    return _named(
        name,
        AppIconButton(
          icon: Icon(blinking ? Icons.stop_circle_outlined : Icons.flare),
          identifier: blinking
              ? 'dashboard-live-action-blink-stop'
              : 'dashboard-live-action-blink',
          tooltip: name,
          styleVariant: ButtonStyleVariant.text,
          isLoading: blink.pending == target,
          onTap: !enabled || blink.isBusy
              ? null
              : () => blinking
                  ? stopNodeBlink(context, ref, node)
                  : startNodeBlink(context, ref, node),
        ));
  }
}
