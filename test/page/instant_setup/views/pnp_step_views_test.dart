import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_auto_update_data_provider.dart';
import 'package:privacy_gui/components/composed/app_node_list_card.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/mode/app_mode_profile.dart';
import 'package:privacy_gui/core/mode/local_mode_profile.dart';
import 'package:privacy_gui/core/mode/remote_mode_profile.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/components/layout_blocks.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_flow_plan.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_night_mode_draft_state.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_night_mode_draft_provider.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_providers.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_guest_step_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_night_mode_step_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_wifi_step_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_your_network_step_view.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/views/night_mode_dialog.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/page/instant_setup/views/components/pnp_steps_not_saved_note.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../layout_gate/collector.dart';
import '../../../layout_gate/families/page_surface_family.dart';
import '../../../layout_gate/surface.dart';
import '../../../util/dashboard/text_readability_probe.dart';
import '../../../mocks/provider_overrides/mock_firmware_update.dart';
import '../../../mocks/provider_overrides/mock_pnp.dart';
import '../../../mocks/test_data/scenes/pnp_scene_data.dart';
import '../../../mocks/test_data/firmware_update_test_data.dart';
import '../../../util/app_test_fonts.dart';

/// The PnP wizard's step pages (#1511 P4) — deliberately **untagged**.
///
/// `run_tests.sh` runs `--exclude-tags="golden||loc||ui"`, so a `ui` tag would
/// keep these out of the PR gate, and the first group is about a production
/// crash.
///
/// ## Where these came from
///
/// `PnpSetupView` was one page for every step and every status screen, with
/// the step in a widget-state `int`. #1378 found it threw on teardown: its four
/// unified-mode controllers were `late final`, assigned only on the form's
/// branch and disposed unconditionally, so leaving the wizard before the form
/// rendered was a `LateInitializationError`. Since #1511 P4 each step is a page
/// of its own whose controllers are created in `initState`, from the step's
/// draft; the status screens are `PnpFlowFrameView`'s
/// (`pnp_flow_frame_view_test.dart`). The teardown guard is kept, per page.
void main() {
  setUpAll(() async {
    // Real fonts: widths and wraps are measured in pixels.
    await loadAppFonts();
  });

  final en = lookupAppLocalizations(const Locale('en'));

  /// The flow on its setting steps, with the plan of a router with a guest
  /// SSID.
  PnpState onTheSteps({
    PnpFlowPlan plan = pnpPlanWithGuest,
    List<NodeEntity>? nodes,
  }) =>
      PnpState(
        phase: const WizardConfiguring(),
        plan: plan,
        meshNodes: nodes ?? [pnpMeshNodes.first],
        serialNumber: 'SN-TEST',
      );

  /// The flow on Your Network — after the save (#1511 P5).
  PnpState onYourNetwork({
    PnpFlowPlan plan = pnpPlanWithGuest,
    List<NodeEntity>? nodes,
  }) =>
      onTheSteps(plan: plan, nodes: nodes).copyWith(
        phase: const WizardYourNetwork(
          ready: WizardWifiReady(ssid: 'Home', password: 'pass1234'),
        ),
      );

  void enlargeSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  /// Bounded pump — the gate's host never settles on a spinner.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// [view] in the app's route scaffolding, its drafts begun at [router].
  Future<FixedPnpNotifier> pumpStep(
    WidgetTester tester,
    Widget view, {
    PnpWizardData router = pnpUnifiedRouter,
    PnpState? state,
    AppModeProfile profile = const LocalModeProfile(),
    DeviceCapabilities? capabilities,
    Locale locale = const Locale('en'),
    String fwupState = '0',
    PnpNightModeSettings? nightMode,
  }) async {
    enlargeSurface(tester);
    final notifier = FixedPnpNotifier(state ?? onTheSteps());
    await runWithOverflowCollection((_) async {
      await tester.pumpWidget(pageSurfaceHost(
        view: view,
        locale: locale,
        overrides: [
          ...pnpOverrides(notifier.build(),
              router: router, nightMode: nightMode),
          pnpProvider.overrideWith(() => notifier),
          appModeProfileProvider.overrideWithValue(profile),
          deviceCapabilitiesProvider.overrideWithValue(capabilities ??
              DeviceCapabilities(const {DeviceCapability.bleOnboarding})),
          // What Add nodes reads when tapped (#2017): idle unless a test says
          // the router is updating.
          firmwareAutoUpdateDataProvider.overrideWith(() =>
              FixedFirmwareAutoUpdateNotifier(
                  FirmwareUpdateTestData.autoUpdateModel(
                      status: fwupState == '0'
                          ? FirmwareAutoUpdateStatus.idle
                          : FirmwareAutoUpdateStatus.installing,
                      rawState: fwupState))),
        ],
        childRoutes: [
          LinksysRoute(
            path: RoutePath.pnpAddNodes,
            name: RouteNamed.pnpAddNodes,
            builder: (context, state) => Scaffold(
              body: Center(
                child: TextButton(
                  // GoRouter's pop, as PnpAddNodesView's Done is off the web.
                  onPressed: () => context.pop(),
                  child: const Text('add nodes page'),
                ),
              ),
            ),
          ),
        ],
      ));
      await settle(tester);
    });
    return notifier;
  }

  Finder buttonLabelled(String label) => find.widgetWithText(AppButton, label);

  group('every step page disposes cleanly (#1378)', () {
    final pages = <String, (Widget, PnpWizardData)>{
      'Wi-Fi, unified': (const PnpWifiStepView(), pnpUnifiedRouter),
      'Wi-Fi, split': (const PnpWifiStepView(), pnpSplitRouter),
      'guest, unified': (const PnpGuestStepView(), pnpUnifiedRouter),
      'guest, split': (const PnpGuestStepView(), pnpSplitRouter),
      'Night Mode': (const PnpNightModeStepView(), pnpUnifiedRouter),
      'Your Network': (const PnpYourNetworkStepView(), pnpUnifiedRouter),
    };
    for (final entry in pages.entries) {
      testWidgets(entry.key, (tester) async {
        final (view, router) = entry.value;
        await pumpStep(tester, view, router: router);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('the Wi-Fi step\'s fields begin at its draft', (tester) async {
    await pumpStep(tester, const PnpWifiStepView());

    // `find.text` reads `EditableText.controller.text`, so it sees the
    // obscured password field too.
    expect(find.text(pnpUnifiedRouter.main.ssid), findsOneWidget);
    expect(find.text(pnpUnifiedRouter.main.password), findsOneWidget);
  });

  group('a step\'s card wraps its content (bench, 2026-11-13)', () {
    // The card was the inner page's own child, so it took the scroll view's
    // minimum height and ran to the bottom of a 2400px surface. No overflow,
    // so the layout gate could not see it; the bench screenshot did.
    for (final entry in <String, Widget>{
      'Wi-Fi': const PnpWifiStepView(),
      'guest': const PnpGuestStepView(),
      'Night Mode': const PnpNightModeStepView(),
      'Your Network': const PnpYourNetworkStepView(),
    }.entries) {
      testWidgets(entry.key, (tester) async {
        await pumpStep(tester, entry.value);

        expect(
            tester.getSize(find.byType(AppCard).first).height, lessThan(1200),
            reason: 'the surface is 2400px tall and no step is half that');
      });
    }
  });

  testWidgets('a split network has a block per band', (tester) async {
    await pumpStep(tester, const PnpWifiStepView(), router: pnpSplitRouter);

    expect(find.byType(AppPasswordInput),
        findsNWidgets(pnpSplitRouter.main.bands.length));
  });

  group('Save is where the plan puts it: the last setting step (#1511 P5)', () {
    testWidgets('a setting step before it ends in Next, with no Save',
        (tester) async {
      await pumpStep(tester, const PnpWifiStepView());
      expect(buttonLabelled(en.next), findsOneWidget);
      expect(buttonLabelled(en.save), findsNothing);
      expect(buttonLabelled(en.back), findsNothing, reason: 'the first step');
    });

    testWidgets('with Night Mode after it, the guest step ends in Next',
        (tester) async {
      await pumpStep(tester, const PnpGuestStepView(),
          state: onTheSteps(plan: pnpPlanWithNightMode));
      expect(buttonLabelled(en.next), findsOneWidget);
      expect(buttonLabelled(en.save), findsNothing);
    });

    for (final (plan, view) in const <(PnpFlowPlan, Widget)>[
      (pnpPlanWithGuest, PnpGuestStepView()),
      (PnpFlowPlan(settingStepIds: ['wifi']), PnpWifiStepView()),
      (pnpPlanWithNightMode, PnpNightModeStepView()),
    ]) {
      testWidgets(
          'the last setting step holds Save: ${plan.stepIds.join(' → ')}',
          (tester) async {
        final notifier = await pumpStep(
          tester,
          view,
          state: onTheSteps(plan: plan),
        );
        expect(buttonLabelled(en.save), findsOneWidget);
        expect(buttonLabelled(en.next), findsNothing);

        await tester.tap(buttonLabelled(en.save));
        await settle(tester);
        expect(notifier.saves, 1);
      });

      testWidgets(
          'Your Network ends in Done, with no Back: '
          '${plan.stepIds.join(' → ')}', (tester) async {
        // 1.x's Your Network did the same (`canBack(false)`, `done`): it is
        // past the save, so there is nothing to go back to edit (D7).
        final notifier = await pumpStep(
          tester,
          const PnpYourNetworkStepView(),
          state: onYourNetwork(plan: plan),
        );
        expect(buttonLabelled(en.done), findsOneWidget);
        expect(buttonLabelled(en.save), findsNothing);
        expect(buttonLabelled(en.back), findsNothing);

        await tester.tap(buttonLabelled(en.done));
        await settle(tester);
        expect(notifier.finishes, 1);
        expect(notifier.saves, 0);
      });
    }
  });

  for (final (name, view, plan) in const <(String, Widget, PnpFlowPlan)>[
    ('guest', PnpGuestStepView(), pnpPlanWithGuest),
    // #1901: the save step whenever the router has a night_mode_LED row.
    ('Night Mode', PnpNightModeStepView(), pnpPlanWithNightMode),
  ]) {
    testWidgets(
        'Back and Save on the $name save step keep their labels whole at '
        '320px, in every locale', (tester) async {
      // The footer is a `Wrap` because Back beside Save overflowed `el` by 17px at
      // 320px on Your Network's first sweep (#1511 P4), when Save was there. A
      // `Wrap` constrains each button to the line, so a button with too little
      // room squeezes its label instead of overflowing — invisible to the layout
      // gate's 234 cells. Since #1511 P5 the pair is on the last setting step:
      // the guest step, or Night Mode when the plan has it. Both verdicts, in
      // the gate skill's rule 4 order: neither subsumes the other.
      final offenders = <String>[];
      for (final locale in AppLocalizations.supportedLocales) {
        await setLayoutSurface(tester, const Size(320, 1600));
        await tester.pumpWidget(KeyedSubtree(
          key: ValueKey(locale.toString()),
          child: pageSurfaceHost(
            view: view,
            locale: locale,
            overrides: pnpOverrides(onTheSteps(plan: plan),
                router: pnpUnifiedRouter, nightMode: pnpNightModeOnElsewhere),
          ),
        ));
        await settle(tester);

        final footer = find.byType(Wrap).last;
        final buttons =
            find.descendant(of: footer, matching: find.byType(AppButton));
        expect(buttons, findsNWidgets(2), reason: '$locale: Back and Save');
        for (var i = 0; i < 2; i++) {
          final label =
              find.descendant(of: buttons.at(i), matching: find.byType(Text));
          if (label.evaluate().length != 1) continue;
          final text = tester.paragraphOf(label).text.toPlainText();
          if (tester.isTextClipped(label)) {
            offenders.add('$locale: "$text" is truncated inside its button');
          } else if (!kLocalesWithoutWordSpaces.contains(locale.toString()) &&
              tester.hasSplitToken(label)) {
            offenders.add('$locale: "$text" broke mid-word inside its button');
          }
        }
      }

      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  }

  // ===========================================================================
  // The Night Mode step (#1901)
  // ===========================================================================
  group('the Night Mode step (#1901)', () {
    Future<void> pumpNightMode(
      WidgetTester tester,
      PnpNightModeSettings read,
    ) =>
        pumpStep(tester, const PnpNightModeStepView(),
            state: onTheSteps(plan: pnpPlanWithNightMode), nightMode: read);

    BuildContext stepContext(WidgetTester tester) =>
        tester.element(find.byType(PnpNightModeStepView));

    String summaryOf(WidgetTester tester) => pnpNightModeSummary(
        stepContext(tester),
        ProviderScope.containerOf(stepContext(tester))
            .read(pnpNightModeDraftProvider));

    AppSwitch theSwitch(WidgetTester tester) =>
        tester.widget<AppSwitch>(find.byType(AppSwitch));

    testWidgets('says where the hours are changed later', (tester) async {
      await pumpNightMode(tester, const PnpNightModeSettings(on: false));

      expect(find.text(en.nodeLightNightMode), findsOneWidget);
      expect(
          find.text(en.pnpNightModeDesc(en.networkTopology)), findsOneWidget);
      expect(find.text(en.pnpNightModeSwitch), findsOneWidget);
    });

    testWidgets('the switch begins at its draft, and an edit goes to it',
        (tester) async {
      await pumpNightMode(tester, const PnpNightModeSettings(on: false));
      expect(theSwitch(tester).value, false);
      expect(theSwitch(tester).identifier, 'pnp-night-mode-enabled');

      await tester.tap(find.byType(AppSwitch));
      await settle(tester);

      final container = ProviderScope.containerOf(stepContext(tester));
      expect(container.read(pnpNightModeDraftProvider).current.on, true);
      expect(theSwitch(tester).value, true);
    });

    group('the line under the switch says what its position means', () {
      testWidgets('off: the lights work as usual', (tester) async {
        await pumpNightMode(
            tester,
            const PnpNightModeSettings(
                on: false, routerHolds: NightModeSetting.on()));

        expect(summaryOf(tester), en.nodeLightAlwaysOnDesc);
        expect(find.text(en.nodeLightAlwaysOnDesc), findsOneWidget);
      });

      testWidgets('on as the router had it: the router\'s own hours',
          (tester) async {
        const holds = NightModeSetting.scheduled(NightModeWindow(22, 6));
        await pumpNightMode(
            tester, const PnpNightModeSettings(on: true, routerHolds: holds));

        expect(summaryOf(tester), nightModeSummary(stepContext(tester), holds),
            reason: 'Save writes nothing here, so the router keeps 10 PM');
      });

      testWidgets('on, dark all day: says so', (tester) async {
        await pumpNightMode(
            tester,
            const PnpNightModeSettings(
                on: true, routerHolds: NightModeSetting.off()));

        expect(summaryOf(tester), en.nodeLightAlwaysOffDesc);
      });

      testWidgets(
          'on, a schedule written elsewhere: the router keeps it, since Save '
          'writes nothing', (tester) async {
        await pumpNightMode(tester, pnpNightModeOnElsewhere);

        expect(summaryOf(tester), en.pnpNightModeKeepsSchedule);
        expect(find.text(en.nodeLightScheduleElsewhere), findsNothing,
            reason: 'its "Saving replaces it" is the node detail\'s promise; '
                'here the switch left on writes nothing');
      });

      testWidgets('turned on: the 1.0 window Save will write', (tester) async {
        await pumpNightMode(
            tester,
            const PnpNightModeSettings(
                on: false, routerHolds: NightModeSetting.on()));

        await tester.tap(find.byType(AppSwitch));
        await settle(tester);

        expect(
          summaryOf(tester),
          nightModeSummary(stepContext(tester),
              const NightModeSetting.scheduled(NightModeWindow.byDefault)),
        );
      });

      testWidgets('turned off and on again: the router\'s own hours',
          (tester) async {
        await pumpNightMode(tester, pnpNightModeOnElsewhere);

        await tester.tap(find.byType(AppSwitch));
        await settle(tester);
        expect(summaryOf(tester), en.nodeLightAlwaysOnDesc);
        await tester.tap(find.byType(AppSwitch));
        await settle(tester);

        expect(summaryOf(tester), en.pnpNightModeKeepsSchedule);
      });
    });

    group('Your Network after the save', () {
      testWidgets('says which step was not saved, and where to do it later',
          (tester) async {
        await pumpStep(tester, const PnpYourNetworkStepView(),
            state: onYourNetwork(plan: pnpPlanWithNightMode)
                .copyWith(stepsNotSaved: const ['night-mode']));

        expect(find.text(en.pnpNightModeNotSaved(en.networkTopology)),
            findsOneWidget);
        expect(buttonLabelled(en.done), findsOneWidget,
            reason: 'setup carries on: the note is not a stop');
      });

      testWidgets('says nothing when every step was saved', (tester) async {
        await pumpStep(tester, const PnpYourNetworkStepView(),
            state: onYourNetwork(plan: pnpPlanWithNightMode));

        expect(find.byType(PnpStepsNotSavedNote), findsNothing,
            reason: 'nor the gap above it');
        expect(find.text(en.pnpNightModeNotSaved(en.networkTopology)),
            findsNothing);
      });
    });
  });

  // ===========================================================================
  // Your Network and Add nodes (#1734)
  // ===========================================================================
  group('Your Network and Add nodes (#1734)', () {
    testWidgets('labels each node by its role, not by its place in the list',
        (tester) async {
      // The nodes keep DataElements order, which does not promise the
      // controller first (#1688 review).
      await pumpStep(
        tester,
        const PnpYourNetworkStepView(),
        state: onYourNetwork(nodes: pnpMeshNodes.reversed.toList()),
      );

      String descriptionOf(String model) => tester
          .widget<AppNodeListCard>(find.ancestor(
              of: find.text(model), matching: find.byType(AppNodeListCard)))
          .description!;
      expect(descriptionOf('MR7500'), 'Master');
      expect(descriptionOf('MX2000'), 'Slave');
    });

    // Reading the nodes again on the way back is the add-nodes route's
    // `onExit`, not this step's, so it is tested against the production route
    // in `test/route/pnp_wizard_route_test.dart`; this harness's stub route has
    // none.
    testWidgets(
        'Add nodes opens the add-nodes page, and closing it comes back to the '
        'step', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpStep(tester, const PnpYourNetworkStepView(),
          state: onYourNetwork());

      expect(find.bySemanticsIdentifier('pnp-add-nodes'), findsOneWidget);
      await runWithOverflowCollection((_) async {
        await tester.tap(buttonLabelled(en.addNodes));
        await settleIgnoringAnimations(tester);
      });
      expect(find.text('add nodes page'), findsOneWidget);

      await runWithOverflowCollection((_) async {
        await tester.tap(find.text('add nodes page'));
        await settleIgnoringAnimations(tester);
      });

      expect(buttonLabelled(en.done), findsOneWidget,
          reason: 'back on the step it was opened from');
      handle.dispose();
    });

    testWidgets(
        'while the router updates its firmware, Add nodes says why and opens '
        'nothing (#2017, REQ-17)', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpStep(tester, const PnpYourNetworkStepView(),
          state: onYourNetwork(), fwupState: '4');

      await runWithOverflowCollection((_) async {
        await tester.tap(buttonLabelled(en.addNodes));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      });
      expect(find.text('add nodes page'), findsNothing);
      expect(find.text(en.addNodesRouterUpdating), findsOneWidget);
      handle.dispose();
    });

    testWidgets('firmware without the onboarding API offers no Add nodes',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpStep(tester, const PnpYourNetworkStepView(),
          state: onYourNetwork(), capabilities: DeviceCapabilities.empty);

      expect(buttonLabelled(en.done), findsOneWidget);
      expect(find.bySemanticsIdentifier('pnp-add-nodes'), findsNothing);
      handle.dispose();
    });

    testWidgets('remote assistance offers no Add nodes', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpStep(tester, const PnpYourNetworkStepView(),
          state: onYourNetwork(), profile: const RemoteModeProfile());

      expect(buttonLabelled(en.done), findsOneWidget);
      expect(find.bySemanticsIdentifier('pnp-add-nodes'), findsNothing);
      handle.dispose();
    });

    testWidgets('a mesh read that found nothing shows no empty list',
        (tester) async {
      await pumpStep(tester, const PnpYourNetworkStepView(),
          state: onYourNetwork(nodes: const []));

      expect(find.byType(AppNodeListCard), findsNothing);
      expect(find.byType(LayoutBlock), findsNothing,
          reason: 'an empty block would be a frame with nothing in it');
      expect(buttonLabelled(en.addNodes), findsOneWidget,
          reason: 'the way to add one does not depend on the list');
    });

    testWidgets('the node roles are the topology\'s localized words',
        (tester) async {
      // In English the old hard-coded 'Master' / 'Slave' and the localized
      // words read the same, so only another locale tells them apart.
      const zhTw = Locale.fromSubtags(languageCode: 'zh', countryCode: 'TW');
      final words = lookupAppLocalizations(zhTw);
      await pumpStep(tester, const PnpYourNetworkStepView(),
          state: onYourNetwork(nodes: pnpMeshNodes), locale: zhTw);

      final descriptions = tester
          .widgetList<AppNodeListCard>(find.byType(AppNodeListCard))
          .map((card) => card.description)
          .toSet();
      expect(descriptions, {words.master, words.slave});
      expect(descriptions, isNot(contains('Master')));
    });
  });
}
