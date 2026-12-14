// Every way out of a running add-nodes session asks the same question
// (linksys/PrivacyGUI#2071), on both entry points.
//
// THE CLOSURE UNDER TEST IS THE PRODUCTION ONE. Each route is pulled out of the
// real tree (`uspDashboardRoute`, `pnpRoute`) and re-hosted over a stub page,
// with its real `onExit` and its real page, so the question measured is the one
// the app asks and the Cancel tapped is the page's own.
//
// The three ways out, and what each reaches in go_router 17.5.0:
//
//   - the back arrow   -> a `pop`: `_handlePopPageWithRouteMatch` consults
//                         `onExit` and vetoes the pop on `false`.
//   - the browser Back -> the platform's `pushRouteInformation` with the
//                         earlier entry: `setNewRoutePath` consults `onExit`
//                         for the match leaving, and keeps the page on `false`.
//   - Cancel           -> the page's own leave (`navigateBack` on the
//                         topology, `context.pop` on PnP off the web), a `pop`.
//
// The flow is pinned at a fixed state and counts its disposals. A dispose is
// the page's Stop(): the real notifier sends it then, which
// `add_nodes_notifier_test.dart` measures ("leaving the page mid-session stops
// it", and the cases around it).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_ui_models.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_notifier.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/add_nodes/views/add_nodes_view.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_providers.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_add_nodes_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/router_provider.dart';

import '../layout_gate/families/page_surface_family.dart';
import '../mocks/provider_overrides/mock_add_nodes.dart';
import '../mocks/provider_overrides/mock_pnp.dart';
import '../mocks/test_data/scenes/add_nodes_scene_data.dart';

/// The connection state, pinned, without the real notifier's `build`.
class _PinnedConnectionNotifier extends Notifier<AppConnectionState>
    implements AppConnectionStateNotifier {
  _PinnedConnectionNotifier(this._value);

  final AppConnectionState _value;

  @override
  AppConnectionState build() => _value;

  /// A sign-out, as the session would report it.
  void signOut() => state = AppConnectionState.loggedOut;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Counts the topology's reads of the devices, and does nothing else.
class _RecordingDevicesDataNotifier extends DevicesDataNotifier {
  int refetches = 0;

  @override
  Future<DevicesData> build() async => DevicesData(
        meshNetwork: MeshNetwork(
          master: MasterNode(
            deviceId: 'GATEWAY',
            model: 'M60',
            manufacturer: 'Linksys',
            serialNumber: 'SN',
            softwareVersion: '2.0.3',
            connectedClients: [],
          ),
          slaves: [],
        ),
      );

  @override
  Future<void> refetch() async => refetches++;
}

/// A flow pinned at one state that counts how often it is disposed.
class _CountedFlow extends FixedAddNodesNotifier {
  _CountedFlow(super.state, this._onDispose);

  final VoidCallback _onDispose;

  @override
  AddNodesState build(AddNodesEntry entry) {
    ref.onDispose(_onDispose);
    return super.build(entry);
  }
}

/// The real `GoRoute` named [name] in [tree].
GoRoute _realRoute(RouteBase tree, String name) {
  GoRoute? found;
  void walk(RouteBase route) {
    if (route is GoRoute && route.name == name) found = route;
    route.routes.forEach(walk);
  }

  walk(tree);
  if (found == null) throw StateError('no route named $name');
  return found!;
}

/// One entry point: its real route and page, and how its leave is seen.
class _Entry {
  const _Entry(this.label, this.tree, this.routeName, this.page);

  final String label;
  final RouteBase tree;
  final String routeName;
  final Type page;

  GoRoute get route => _realRoute(tree, routeName);
}

/// A session that has reached two nodes: one already added (onboarded, with no
/// AL MAC to look it up by, so its row reads Added) and one being handed the
/// network (Onboarding), which may still come online.
const _counted = AddNodesState(
  phase: AddNodesPhase.onboarding,
  nodes: [
    AddNodesNodeUIModel(
      bleMacAddress: 'AA:BB:CC:00:05:01',
      status: OnboardingNodeStatus.onboarded,
      modelNumber: 'M60',
    ),
    AddNodesNodeUIModel(
      bleMacAddress: 'AA:BB:CC:00:05:03',
      status: OnboardingNodeStatus.onboarding,
      modelNumber: 'M60',
    ),
  ],
);

/// A session whose only node reads Connecting: a stop before its onboard
/// command leaves nothing behind.
const _connectingOnly = AddNodesState(
  phase: AddNodesPhase.onboarding,
  nodes: [
    AddNodesNodeUIModel(
      bleMacAddress: 'AA:BB:CC:00:05:05',
      status: OnboardingNodeStatus.connecting,
    ),
  ],
);

const _question = 'Stop adding nodes?';
const _addedLine = '1 node is already added and stays in your network.';
const _mayLine =
    '1 node may still come online. It can take a few minutes to show up.';

void main() {
  final entries = [
    _Entry(
        'the topology', uspDashboardRoute, RouteNamed.addNodes, AddNodesView),
    _Entry('PnP', pnpRoute, RouteNamed.pnpAddNodes, PnpAddNodesView),
  ];

  for (final entry in entries) {
    group('leaving ${entry.label}\'s add nodes (#2071)', () {
      late int disposals;
      late _RecordingDevicesDataNotifier devices;
      late FixedPnpNotifier pnp;
      late GoRouter router;
      late List<MethodCall> history;
      late _PinnedConnectionNotifier connectionState;

      /// The page's own read of the nodes once it is left.
      int rereads() =>
          entry.page == AddNodesView ? devices.refetches : pnp.meshRefreshes;

      Finder page() => find.byType(entry.page);

      /// The waiting phases animate for ever, so no pumpAndSettle.
      Future<void> settle(WidgetTester tester) async {
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      /// Opens the page over a stub, at [state], and returns once it shows.
      Future<void> open(
        WidgetTester tester,
        AddNodesState state, {
        AppConnectionState connection = AppConnectionState.authenticated,
      }) async {
        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        disposals = 0;
        devices = _RecordingDevicesDataNotifier();
        pnp = FixedPnpNotifier(PnpState.initial());
        history = [];
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.navigation, (call) async {
          if (call.method == 'routeInformationUpdated') history.add(call);
          return null;
        });
        addTearDown(() => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.navigation, null));

        final real = entry.route;
        await tester.pumpWidget(pageSurfaceHost(
          view: const Scaffold(body: Text('under')),
          locale: const Locale('en'),
          overrides: [
            addNodesProvider
                .overrideWith(() => _CountedFlow(state, () => disposals++)),
            appConnectionStateProvider.overrideWith(
                () => connectionState = _PinnedConnectionNotifier(connection)),
            devicesDataProvider.overrideWith(() => devices),
            pnpProvider.overrideWith(() => pnp),
          ],
          extraRoutes: [
            GoRoute(
              path: '/signedOut',
              builder: (_, __) => const Scaffold(body: Text('signed out')),
            ),
          ],
          childRoutes: [
            GoRoute(
              name: real.name,
              path: real.path,
              onExit: real.onExit,
              builder: real.builder,
            ),
          ],
        ));
        await tester.pump();
        router = GoRouter.of(tester.element(find.text('under')));
        router.pushNamed(real.name!);
        await settle(tester);
        expect(page(), findsOneWidget);
      }

      /// The browser's Back: the platform hands back the entry before the
      /// page's, as the router recorded it.
      Future<void> browserBack(
          WidgetTester tester, Map<Object?, Object?> to) async {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/navigation',
          const JSONMethodCodec().encodeMethodCall(MethodCall(
              'pushRouteInformation',
              {'location': to['uri'], 'state': to['state']})),
          (_) {},
        );
        await settle(tester);
      }

      Future<void> answer(WidgetTester tester, String label) async {
        await tester.tap(find.text(label));
        await settle(tester);
      }

      testWidgets('the back arrow asks, telling the two counts apart',
          (tester) async {
        await open(tester, _counted);

        router.pop();
        await settle(tester);

        expect(find.text(_question), findsOneWidget);
        expect(find.text(_addedLine), findsOneWidget);
        expect(find.text(_mayLine), findsOneWidget);
        expect(page(), findsOneWidget,
            reason: 'nothing left before the answer');
      });

      testWidgets('Keep adding keeps the page and stops nothing',
          (tester) async {
        await open(tester, _counted);
        router.pop();
        await settle(tester);

        await answer(tester, 'Keep adding');

        expect(find.text(_question), findsNothing);
        expect(page(), findsOneWidget);
        expect(disposals, 0, reason: 'the flow is not disposed, so no Stop()');
        expect(rereads(), 0);
      });

      testWidgets('Stop leaves, which stops the session once', (tester) async {
        await open(tester, _counted);
        router.pop();
        await settle(tester);

        await answer(tester, 'Stop');

        expect(page(), findsNothing);
        expect(find.text('under'), findsOneWidget);
        expect(disposals, 1);
        expect(rereads(), 1);
      });

      testWidgets('Cancel asks the same question, once', (tester) async {
        await open(tester, _counted);

        await tester.tap(find.text('Cancel'));
        await settle(tester);

        expect(find.text(_question), findsOneWidget,
            reason: 'asked by the route, not by the button as well');
        await answer(tester, 'Stop');
        expect(find.text(_question), findsNothing);
        expect(page(), findsNothing);
        expect(disposals, 1);
      });

      testWidgets(
          'the browser Back asks; Keep adding keeps the page and the history '
          'in step with it', (tester) async {
        await open(tester, _counted);
        final before = history.first.arguments as Map<Object?, Object?>;
        final pageEntry = history.last.arguments as Map<Object?, Object?>;
        expect(pageEntry['replace'], isFalse,
            reason: 'opening the page pushed an entry of its own');
        history.clear();

        await browserBack(tester, before);
        expect(find.text(_question), findsOneWidget);
        await answer(tester, 'Keep adding');

        expect(page(), findsOneWidget);
        expect(disposals, 0);
        final restored = history.single.arguments as Map<Object?, Object?>;
        expect(restored['replace'], isFalse,
            reason: 'the browser moved back an entry, so one is pushed again');
        expect(restored['state'], pageEntry['state'],
            reason: 'and it is the page kept, not the one the browser went to');

        // So the next Back asks again rather than leaving the app.
        history.clear();
        await browserBack(tester, before);
        expect(find.text(_question), findsOneWidget);
        await answer(tester, 'Stop');
        expect(page(), findsNothing);
        expect(disposals, 1);
        expect(history, isEmpty, reason: 'a Back that leaves reports nothing');
      });

      for (final way in ['the back arrow', 'Cancel', 'the browser Back']) {
        testWidgets('with nothing counted, $way leaves at once',
            (tester) async {
          await open(tester, _connectingOnly);
          final before = history.first.arguments as Map<Object?, Object?>;

          switch (way) {
            case 'the back arrow':
              router.pop();
              await settle(tester);
            case 'Cancel':
              await tester.tap(find.text('Cancel'));
              await settle(tester);
            default:
              await browserBack(tester, before);
          }

          expect(find.text(_question), findsNothing);
          expect(page(), findsNothing);
          expect(disposals, 1, reason: 'which sends the one Stop()');
        });
      }

      testWidgets(
          'a way out taken while the question is open is refused, and the '
          'open question answers for the page', (tester) async {
        await open(tester, _counted);
        final before = history.first.arguments as Map<Object?, Object?>;
        router.pop();
        await settle(tester);
        expect(find.text(_question), findsOneWidget);
        history.clear();

        await browserBack(tester, before);

        expect(find.text(_question), findsOneWidget,
            reason: 'one question, not a second stacked over it');
        expect(page(), findsOneWidget);
        expect((history.single.arguments as Map)['replace'], isFalse,
            reason: 'the refused Back has its entry put back');

        await answer(tester, 'Stop');
        expect(find.text(_question), findsNothing,
            reason: 'no question is left over the page under');
        expect(page(), findsNothing);
        expect(disposals, 1);
      });

      testWidgets('after the session has ended, leaving asks nothing',
          (tester) async {
        // Waiting on DataElements: there is no session left to stop.
        await open(tester, addNodesWaitingOnlineState);

        router.pop();
        await settle(tester);

        expect(find.text(_question), findsNothing);
        expect(page(), findsNothing);
      });

      testWidgets(
          'winding down from our own stop, the back arrow leaves without the '
          'question (#2072)', (tester) async {
        await open(tester, addNodesStoppingState);

        router.pop();
        await settle(tester);

        expect(find.text(_question), findsNothing);
        expect(page(), findsNothing);
        expect(disposals, 1);
      });

      testWidgets('signed out, the back arrow leaves without the question',
          (tester) async {
        await open(tester, _counted, connection: AppConnectionState.loggedOut);

        router.pop();
        await settle(tester);

        expect(find.text(_question), findsNothing);
        expect(page(), findsNothing);
      });

      testWidgets(
          'signing out while the question is open takes the question away '
          'with the page', (tester) async {
        await open(tester, _counted);
        router.pop();
        await settle(tester);
        expect(find.text(_question), findsOneWidget);

        // The sign-out redirect: a `go` past the page, which is let go
        // unasked once signed out, and the question goes with it.
        connectionState.signOut();
        router.go('/signedOut');
        await settle(tester);

        expect(find.text('signed out'), findsOneWidget);
        expect(find.text(_question), findsNothing,
            reason: 'no question left over the next page');
        expect(page(), findsNothing);
        expect(disposals, 1);
      });
    });
  }
}
