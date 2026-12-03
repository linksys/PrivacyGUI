import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_provider.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_state.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';

/// `nodeLightDataProvider` holding [model], for views and goldens that pump a
/// page showing the node light controls.
///
/// [refresh] does not read: it only counts, so a test can assert that a page
/// re-reads the lights when it opens.
class FixedNodeLightDataNotifier extends NodeLightDataNotifier {
  FixedNodeLightDataNotifier(this.model);

  final NodeLightsUIModel model;

  int refreshes = 0;

  @override
  Future<NodeLightsUIModel> build() async => model;

  @override
  Future<void> refresh() async => refreshes++;
}

/// `nodeBlinkProvider` holding [fixed]: no write, no countdown.
class FixedNodeBlinkNotifier extends NodeBlinkNotifier {
  FixedNodeBlinkNotifier(this.fixed);

  final NodeBlinkState fixed;

  @override
  NodeBlinkState build() => fixed;

  @override
  Future<void> start(NodeLightTarget node) async {}

  @override
  Future<void> stop(NodeLightTarget node) async {}
}

/// The node light providers holding [lights] and [blink].
List<Override> nodeLightOverrides(
  NodeLightsUIModel lights, {
  NodeBlinkState blink = const NodeBlinkState(),
}) =>
    [
      nodeLightDataProvider
          .overrideWith(() => FixedNodeLightDataNotifier(lights)),
      nodeBlinkProvider.overrideWith(() => FixedNodeBlinkNotifier(blink)),
    ];
