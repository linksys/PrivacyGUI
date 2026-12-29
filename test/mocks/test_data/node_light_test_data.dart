import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';

/// Raw `Device.LEDs` Get rows for `UspNodeLightService` tests, and UI models
/// for provider and view tests (constitution Article I §1.6.2).
///
/// Shaped after ledsmngr's browse (linksys/feed_usp#81 `browse_led_inst`):
/// one `Identified_LED` row per DataElements Device, the controller's
/// `night_mode_LED` right after its own, numbered 1..N in topology order. The
/// default mesh is a controller on DataElements `Device.1` and two agents on
/// `Device.4` and `Device.6`, so the agents' rows are `LED.3` and `LED.4`,
/// matching neither agent's DataElements instance. MACs are placeholders.
///
/// The bench read of 2026-12-03 (FW 2.0.4.26112904, #1902) had one agent, on
/// `Device.3`, whose row was `LED.3`: the two numbers can coincide, which is
/// why this fixture keeps them apart.
class NodeLightTestData {
  static const ledTable = 'Device.LEDs.LED.';
  static const dataElementsDevice = 'Device.WiFi.DataElements.Network.Device.';

  static const controllerMac = '02:00:00:00:00:01';
  static const agentMac = '02:00:00:00:00:04';
  static const secondAgentMac = '02:00:00:00:00:06';

  /// The agents' DataElements instances in the default mesh.
  static const agentDataElements = 4;
  static const secondAgentDataElements = 6;

  /// Night mode's default schedule: dark 0–8, lit 8–20, dark 20–24.
  static const defaultSchedule = [
    (dark: true, hours: 8),
    (dark: false, hours: 12),
    (dark: true, hours: 4),
  ];

  /// The default mesh's rows, in browse order.
  static const defaultNodes = [
    (mac: controllerMac, dataElements: 1, controller: true),
    (mac: agentMac, dataElements: agentDataElements, controller: false),
    (
      mac: secondAgentMac,
      dataElements: secondAgentDataElements,
      controller: false
    ),
  ];

  /// The Get response for [nodes], numbered as ledsmngr numbers them.
  ///
  /// [blinking] names the AL-MACs whose `Identified_LED` is on. [macCase]
  /// rewrites each Alias MAC, as a firmware answering in lower case would.
  static Map<String, dynamic> rows({
    List<({String mac, int dataElements, bool controller})> nodes =
        defaultNodes,
    bool nightModeEnabled = false,
    List<({bool dark, int hours})> schedule = defaultSchedule,
    Set<String> blinking = const {},
    String Function(String mac)? macCase,
  }) {
    final rows = <String, dynamic>{};
    var instance = 0;
    for (final node in nodes) {
      final mac = macCase?.call(node.mac) ?? node.mac;
      instance++;
      rows.addAll(identifyRow(
        instance,
        alias: 'cpe-$mac-Identified_LED',
        name: '$dataElementsDevice${node.dataElements}-Identified_LED',
        on: blinking.contains(node.mac),
      ));
      if (node.controller) {
        instance++;
        rows.addAll(nightModeRow(
          instance,
          alias: 'cpe-$mac-night_mode_LED',
          name: '$dataElementsDevice${node.dataElements}-night_mode_LED',
          enabled: nightModeEnabled,
          schedule: schedule,
        ));
      }
    }
    return rows;
  }

  /// One `Identified_LED` row at `LED.[instance]`, with its two fixed
  /// CycleElements.
  static Map<String, dynamic> identifyRow(
    int instance, {
    required String alias,
    required String name,
    bool on = false,
  }) {
    final p = '$ledTable$instance.';
    return {
      '${p}Alias': alias,
      '${p}Name': name,
      '${p}Enable': on,
      '${p}Status': on ? 'InUse' : 'Disabled',
      '${p}CyclePeriodRepetitions': on ? '17' : '0',
      '${p}CycleElementNumberOfEntries': '2',
      '${p}CycleElement.1.Order': '1',
      '${p}CycleElement.1.Color': 'FFFFFF',
      '${p}CycleElement.1.Duration': '500',
      '${p}CycleElement.2.Order': '2',
      '${p}CycleElement.2.Color': '000000',
      '${p}CycleElement.2.Duration': '500',
    };
  }

  /// The `night_mode_LED` row at `LED.[instance]`, one CycleElement per range
  /// of [schedule].
  static Map<String, dynamic> nightModeRow(
    int instance, {
    required String alias,
    required String name,
    bool enabled = false,
    List<({bool dark, int hours})> schedule = defaultSchedule,
  }) {
    final p = '$ledTable$instance.';
    return {
      '${p}Alias': alias,
      '${p}Name': name,
      '${p}Enable': enabled,
      '${p}Status': enabled ? 'InUse' : 'Disabled',
      '${p}CyclePeriodRepetitions': '-1',
      '${p}CycleElementNumberOfEntries': '${schedule.length}',
      for (final (i, range) in schedule.indexed) ...{
        '${p}CycleElement.${i + 1}.Order': '${i + 1}',
        '${p}CycleElement.${i + 1}.Color': range.dark ? '000000' : 'FFFFFF',
        '${p}CycleElement.${i + 1}.Duration': '${range.hours * 3600000}',
      },
    };
  }

  /// A Set the router applied.
  static const setApplied = <String, dynamic>{
    'success': true,
    'result': {'data': <String, dynamic>{}, 'errors': <Object>[]},
  };

  /// The key of [mac]'s `Identified_LED` row on DataElements [dataElements].
  static LedRowKey identifyKey(String mac, int dataElements) => LedRowKey(
        kind: LedRowKind.identify,
        alMac: mac,
        dataElementsRow: uspRowId('$dataElementsDevice$dataElements.'),
      );

  /// The default mesh as `UspNodeLightService.fetch()` returns it, its night
  /// mode holding [schedule].
  static NodeLightsUIModel uiModel({
    bool nightModeEnabled = false,
    List<LedRowKey>? identifyLights,
    List<({bool dark, int hours})> schedule = defaultSchedule,
  }) =>
      NodeLightsUIModel(
        identifyLights: identifyLights ??
            [
              identifyKey(controllerMac, 1),
              identifyKey(agentMac, agentDataElements),
              identifyKey(secondAgentMac, secondAgentDataElements),
            ],
        nightMode: NightModeLightUIModel(
          enabled: nightModeEnabled,
          ranges: [
            for (final range in schedule)
              NightModeRangeUIModel(
                  isDark: range.dark, durationMs: range.hours * 3600000),
          ],
        ),
      );

  /// The target of [mac] on DataElements [dataElements], as the node detail
  /// page builds it from the node.
  static NodeLightTarget target(String mac, int dataElements) =>
      NodeLightTarget(
        alMac: mac,
        dataElementsRow: uspRowId('$dataElementsDevice$dataElements.'),
      );
}
