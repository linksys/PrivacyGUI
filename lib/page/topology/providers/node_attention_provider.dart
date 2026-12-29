import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/helpers/node_attention.dart';

/// The mesh nodes that need attention, by `deviceId`, held across the
/// router's readings (review finding 8): a node enters at the grading's poor
/// threshold and leaves a margin above it ([nextNodeAttention]), so the
/// topology page, its dashboard card and Live draw it in one state while its
/// backhaul hovers at -78 dBm.
///
/// Not autoDispose: what it holds is the history, which a page that closes
/// and opens again would otherwise lose.
final nodeAttentionProvider =
    NotifierProvider<NodeAttentionNotifier, Set<String>>(
  NodeAttentionNotifier.new,
);

class NodeAttentionNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    ref.listen(devicesDataProvider, (_, next) {
      final network = next.valueOrNull?.meshNetwork;
      if (network == null) return;
      final held = nextNodeAttention(network.slaves, state);
      if (!const SetEquality<String>().equals(held, state)) state = held;
    });
    final network = ref.read(devicesDataProvider).valueOrNull?.meshNetwork;
    return network == null
        ? const {}
        : nextNodeAttention(network.slaves, const {});
  }
}
