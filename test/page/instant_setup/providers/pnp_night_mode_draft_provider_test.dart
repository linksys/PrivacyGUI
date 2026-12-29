import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_night_mode_draft_state.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_night_mode_draft_provider.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';

import '../../../mocks/provider_overrides/mock_node_light.dart';
import '../../../mocks/test_data/node_light_test_data.dart';

/// The node lights' L1 whose first read fails.
class _FailingNodeLightData extends NodeLightDataNotifier {
  @override
  Future<NodeLightsUIModel> build() async =>
      throw const NetworkError(detail: 'Device.LEDs read failed');
}

/// The PnP Night Mode step's draft (#1901): one switch, begun at what the
/// router holds, whose Save writes the 1.0 window or turns night mode off.
void main() {
  final router = PnpWizardData(
    main: PnpMainWifiSettings(
      ssid: 'TestSSID',
      password: 'TestPass123',
      ssidRows: [uspRowId('Device.WiFi.SSID.1.')],
      accessPointRows: [uspRowId('Device.WiFi.AccessPoint.1.')],
    ),
  );

  /// A container whose node lights' L1 has read [lights], and the draft begun
  /// on it, as the flow begins it once the step's own read is back.
  Future<ProviderContainer> begunOn(NodeLightsUIModel lights) async {
    final container = ProviderContainer(overrides: [
      nodeLightDataProvider
          .overrideWith(() => FixedNodeLightDataNotifier(lights)),
    ]);
    addTearDown(container.dispose);
    container.listen(pnpNightModeDraftProvider, (_, __) {});
    await container.read(nodeLightDataProvider.future);
    container.read(pnpNightModeDraftProvider.notifier).begin(router);
    return container;
  }

  PnpNightModeDraftState draftOf(ProviderContainer c) =>
      c.read(pnpNightModeDraftProvider);
  PnpNightModeDraftNotifier editOf(ProviderContainer c) =>
      c.read(pnpNightModeDraftProvider.notifier);

  group('begins at what the router holds', () {
    test('night mode off: the switch is off', () async {
      final c = await begunOn(NodeLightTestData.uiModel());

      expect(draftOf(c).current.on, false);
      expect(draftOf(c).current.routerHolds?.choice, NightModeChoice.on);
      expect(editOf(c).isDirty(), false);
    });

    test('night mode on, 8 PM to 8 AM: the switch is on', () async {
      // A router out of the box can already be here (FWDEV#244's switch, or an
      // earlier configuration), and a switch shown off over it would turn it
      // off on Save.
      final c =
          await begunOn(NodeLightTestData.uiModel(nightModeEnabled: true));

      expect(draftOf(c).current.on, true);
      expect(
        draftOf(c).current.routerHolds,
        const NightModeSetting.scheduled(NightModeWindow.byDefault),
      );
    });

    test('dark all day counts as on: some hour is dark', () async {
      final c = await begunOn(NodeLightTestData.uiModel(
        nightModeEnabled: true,
        schedule: const [(dark: true, hours: 24)],
      ));

      expect(draftOf(c).current.on, true);
      expect(draftOf(c).current.routerHolds, const NightModeSetting.off());
    });

    test('a schedule written elsewhere, not one window, counts as on',
        () async {
      final c = await begunOn(NodeLightTestData.uiModel(
        nightModeEnabled: true,
        schedule: const [
          (dark: true, hours: 2),
          (dark: false, hours: 10),
          (dark: true, hours: 2),
          (dark: false, hours: 10),
        ],
      ));

      expect(draftOf(c).current.on, true);
      expect(draftOf(c).current.routerHolds,
          const NightModeSetting.unrepresentable());
    });

    test('enabled with no dark hour reads off: the lights work as usual',
        () async {
      final c = await begunOn(NodeLightTestData.uiModel(
        nightModeEnabled: true,
        schedule: const [(dark: false, hours: 24)],
      ));

      expect(draftOf(c).current.on, false);
      expect(editOf(c).target, isNull,
          reason: 'left off, nothing is written: the lights already work as '
              'usual all day');
    });

    test(
        'enabled on ranges the firmware would not accept reads on: which '
        'hours are dark cannot be told', () async {
      final c = await begunOn(NodeLightTestData.uiModel(
        nightModeEnabled: true,
        schedule: const [(dark: true, hours: 5)],
      ));

      expect(draftOf(c).current.on, true);
    });

    test('a router without the row begins off, holding nothing', () async {
      // Such a router has no step (the step's own read leaves it out); the
      // draft still begins somewhere defined.
      final c = await begunOn(const NodeLightsUIModel.unsupported());

      expect(draftOf(c).current,
          const PnpNightModeSettings(on: false, routerHolds: null));
    });

    test('an L1 whose read failed begins off, holding nothing', () async {
      final container = ProviderContainer(overrides: [
        nodeLightDataProvider.overrideWith(_FailingNodeLightData.new),
      ]);
      addTearDown(container.dispose);
      await expectLater(
          container.read(nodeLightDataProvider.future), throwsA(anything));

      container.read(pnpNightModeDraftProvider.notifier).begin(router);

      expect(container.read(pnpNightModeDraftProvider).current,
          const PnpNightModeSettings(on: false, routerHolds: null));
    });
  });

  group('target: what Save writes', () {
    test('nothing while the switch is where the router had it', () async {
      final c =
          await begunOn(NodeLightTestData.uiModel(nightModeEnabled: true));

      expect(editOf(c).target, isNull);

      editOf(c)
        ..setOn(false)
        ..setOn(true);
      expect(editOf(c).isDirty(), false);
      expect(editOf(c).target, isNull,
          reason: 'switched away and back is no edit: the router keeps its '
              'own hours');
    });

    test('turned on: the 1.0 window, 8 PM to 8 AM', () async {
      final c = await begunOn(NodeLightTestData.uiModel());

      editOf(c).setOn(true);

      expect(editOf(c).isDirty(), true);
      expect(editOf(c).target,
          const NightModeSetting.scheduled(NightModeWindow.byDefault));
    });

    test('turned off: night mode off, the lights normal all day', () async {
      final c =
          await begunOn(NodeLightTestData.uiModel(nightModeEnabled: true));

      editOf(c).setOn(false);

      expect(editOf(c).target, const NightModeSetting.on());
    });

    test('a switch is always a value Save can write', () async {
      final c = await begunOn(NodeLightTestData.uiModel());

      expect(editOf(c).isValid(), true);
      editOf(c).setOn(true);
      expect(editOf(c).isValid(), true);
    });
  });

  test('revert puts the switch back where the router had it', () async {
    final c = await begunOn(NodeLightTestData.uiModel());
    editOf(c).setOn(true);

    editOf(c).revert();

    expect(draftOf(c).current.on, false);
    expect(editOf(c).isDirty(), false);
  });

  group('markAsSaved: the baseline becomes what was written', () {
    test('turned on and saved: clean, holding the 1.0 window', () async {
      final c = await begunOn(NodeLightTestData.uiModel());
      editOf(c).setOn(true);

      editOf(c).markAsSaved();

      expect(editOf(c).isDirty(), false);
      expect(
        draftOf(c).current,
        const PnpNightModeSettings(
          on: true,
          routerHolds: NightModeSetting.scheduled(NightModeWindow.byDefault),
        ),
      );
    });

    test(
        'switching back after a save is an edit, and writes night mode off — '
        'the save that has to follow when the Wi-Fi write failed', () async {
      final c = await begunOn(NodeLightTestData.uiModel());
      editOf(c)
        ..setOn(true)
        ..markAsSaved();

      editOf(c).setOn(false);

      expect(editOf(c).isDirty(), true);
      expect(editOf(c).target, const NightModeSetting.on(),
          reason: 'measured against the first read, the switch would be back '
              'where it started and nothing would be written, while the '
              'router keeps 8 PM to 8 AM');
    });

    test('with nothing written, the router\'s own hours stay', () async {
      final c = await begunOn(NodeLightTestData.uiModel(
        nightModeEnabled: true,
        schedule: const [(dark: true, hours: 24)],
      ));

      editOf(c).markAsSaved();

      expect(draftOf(c).current.routerHolds, const NightModeSetting.off());
    });
  });

  test('toMap names the switch as read and as edited', () async {
    final c = await begunOn(NodeLightTestData.uiModel());
    editOf(c).setOn(true);

    expect(draftOf(c).toMap(), {'originalOn': false, 'currentOn': true});
  });
}
