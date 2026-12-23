import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_flow_plan.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_setting_steps_provider.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_setting_step_pages.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/router_provider.dart';

/// The PnP setting steps are one list per layer (#1511 P4): `kPnpSettingSteps`
/// (the flow's — inclusion condition and draft) and `pnpSettingStepPages` (the
/// page's — label and view), because a provider may not import a view. These
/// keep them one list in effect.
void main() {
  test('both lists name the same steps, in the same order', () {
    expect(
      pnpSettingStepPages.map((p) => p.id),
      kPnpSettingSteps.map((s) => s.id),
      reason: 'a step added to one list and not the other is a step the flow '
          'plans and no page shows, or a page no plan reaches',
    );
  });

  group('buildPnpFlowPlan', () {
    final main = PnpMainWifiSettings(
      ssid: 'TestSSID',
      password: 'TestPass123',
      ssidRows: [uspRowId('Device.WiFi.SSID.1.')],
      accessPointRows: [uspRowId('Device.WiFi.AccessPoint.1.')],
    );
    final guest = PnpGuestWifiSettings(
      enabled: false,
      ssid: 'TestSSID-guest',
      password: 'GuestPass123',
      ssidRows: [uspRowId('Device.WiFi.SSID.3.')],
      accessPointRows: [uspRowId('Device.WiFi.AccessPoint.3.')],
    );

    test(
        'a step with a read of its own is in the plan unless the read left '
        'it out (#1901)', () {
      expect(
        buildPnpFlowPlan(PnpWizardData(main: main, guest: guest))
            .settingStepIds,
        ['wifi', 'guest', kPnpNightModeStepId],
      );
      expect(
        buildPnpFlowPlan(PnpWizardData(main: main),
            offRouter: {kPnpNightModeStepId}).settingStepIds,
        ['wifi'],
      );
    });

    test('Night Mode is the last setting step, so it holds Save', () {
      final plan = buildPnpFlowPlan(PnpWizardData(main: main));

      expect(plan.saveStepId, kPnpNightModeStepId);
    });
  });

  test('a step that writes on its own reads on its own', () {
    // Its draft begins at that read; a step with a write and no read would
    // begin at nothing and write over what the router holds.
    for (final step in kPnpSettingSteps) {
      if (step.saveBeforeWifi != null) {
        expect(step.read, isNotNull, reason: step.id);
      }
    }
  });

  test('every step id is kebab-case: the stepper segment carries it', () {
    // Constitution Article XVI §16.3.
    for (final step in kPnpSettingSteps) {
      expect(step.id, matches(RegExp(r'^[a-z][a-z0-9]*(-[a-z0-9]+)*$')),
          reason: step.id);
    }
  });

  test('no setting step takes Your Network\'s id', () {
    expect(kPnpSettingSteps.map((s) => s.id),
        isNot(contains(PnpFlowPlan.yourNetworkStepId)));
  });

  test('every step has its route under /pnp/pnpConfig, named for its id', () {
    final config = pnpRoute.routes
        .whereType<GoRoute>()
        .singleWhere((r) => r.name == RouteNamed.pnpConfig);
    final steps = {
      for (final r in config.routes.whereType<GoRoute>()) r.path: r.name,
    };

    for (final id in [
      ...kPnpSettingSteps.map((s) => s.id),
      PnpFlowPlan.yourNetworkStepId,
    ]) {
      expect(steps[id], RouteNamed.pnpStep(id), reason: id);
    }
  });
}
