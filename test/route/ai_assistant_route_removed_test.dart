// #2161: the `uspAiAssistant` route is removed with the in-app AI assistant.
//
// AC7: navigating directly to the old URL must end up in the app's existing
// unknown-route handling — no blank screen and no uncaught exception.
//
// What that handling is, read from `lib/route/router_provider.dart`: the app's
// `GoRouter` declares no `errorBuilder`, so an unmatched location renders
// go_router's own error page (a Material "Page Not Found" screen, because the app
// is a `MaterialApp.router`). The top-level `redirect` does not rescue it: for a
// `/usp*` location it either sends a session-less user to login, or, with a session
// held, returns the location unchanged — and an unchanged unmatched location is
// exactly the error page. (`remote_assistance_entry_gate_test.dart` relies on the
// same go_router behaviour for `/remoteAssistance` in a local build.)
//
// So the test uses the real route tables both surfaces compose
// (`LocalSurface().routes()` / `RemoteSurface().routes()`) with no extra handling,
// and checks the match first, structurally, then the rendered result.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/page/_shared/mode/local_surface.dart';
import 'package:privacy_gui/page/_shared/mode/remote_surface.dart';
import 'package:privacy_gui/route/router_provider.dart' show routerKey;

/// The location `RoutePath.uspAiAssistant` held before #2161, spelled out
/// because the constant no longer exists.
const _oldAiAssistantLocation = '/uspAiAssistant';

void main() {
  for (final (mode, routes) in [
    ('local', () => const LocalSurface().routes()),
    ('remote', () => const RemoteSurface().routes()),
  ]) {
    group('the old AI assistant URL in a $mode build (#2161)', () {
      test('matches no route', () {
        // The production root key: nested routes name it as their
        // parentNavigatorKey, so go_router refuses the table without it.
        final router = GoRouter(
          navigatorKey: routerKey,
          routes: routes(),
          initialLocation: '/',
        );
        addTearDown(router.dispose);
        final match =
            router.configuration.findMatch(Uri.parse(_oldAiAssistantLocation));
        expect(
          match.isError,
          isTrue,
          reason: '$_oldAiAssistantLocation still resolves to a route, so the '
              'AI assistant page is reachable by URL after #2161 removed it',
        );
      });

      testWidgets('renders the unknown-route page, with no exception',
          (tester) async {
        final router = GoRouter(
          navigatorKey: routerKey,
          routes: routes(),
          initialLocation: _oldAiAssistantLocation,
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Page Not Found'), findsOneWidget,
            reason: 'not the unknown-route page: either a blank screen or a '
                'route still answers $_oldAiAssistantLocation');
        expect(
          router.routerDelegate.currentConfiguration.isError,
          isTrue,
        );
      });
    });
  }
}
