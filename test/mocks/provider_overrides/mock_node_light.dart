import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/night_mode_provider.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_provider.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_state.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';

/// `nodeLightDataProvider` holding [model], for views and goldens that pump a
/// page showing the node light controls.
///
/// [refresh] does not read: it only counts, so a test can assert that a page
/// re-reads the lights when it opens.
///
/// With [refreshError], a refresh ends in that error beside [model], as a
/// re-read that failed does.
class FixedNodeLightDataNotifier extends NodeLightDataNotifier {
  FixedNodeLightDataNotifier(this.model, {this.refreshError});

  final NodeLightsUIModel model;
  final ServiceError? refreshError;

  int refreshes = 0;

  @override
  Future<NodeLightsUIModel> build() async => model;

  @override
  Future<void> refresh({bool afterWrite = false}) async {
    refreshes++;
    if (refreshError case final error?) {
      state = AsyncError<NodeLightsUIModel>(error, StackTrace.current);
    }
  }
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

/// `nightModeProvider` whose save throws [error], or does nothing when it is
/// null, after a beat: the dialog's busy Save shows first, as with a real
/// write.
class FixedNightModeNotifier extends NightModeNotifier {
  FixedNightModeNotifier({this.error});

  final ServiceError? error;

  @override
  Future<void> save(NightModeSetting target) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (error case final error?) throw error;
  }
}

/// The node light providers holding [lights] and [blink]; a night mode save
/// throws [saveError] when there is one.
List<Override> nodeLightOverrides(
  NodeLightsUIModel lights, {
  NodeBlinkState blink = const NodeBlinkState(),
  ServiceError? saveError,
}) =>
    [
      nodeLightDataProvider
          .overrideWith(() => FixedNodeLightDataNotifier(lights)),
      nodeBlinkProvider.overrideWith(() => FixedNodeBlinkNotifier(blink)),
      nightModeProvider
          .overrideWith(() => FixedNightModeNotifier(error: saveError)),
    ];
