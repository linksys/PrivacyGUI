import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/advanced_settings/_advanced_settings.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/administration_setting_notifier_mocks.dart';
import '../../../../test_data/administration_settings_test_state.dart';

const _ids = [
  'administration-management-wifi',
  'administration-upnp',
  'administration-upnp-users-configure',
  'administration-upnp-users-disable-internet',
  'administration-sip-alg',
  'administration-express-forwarding',
];

// E2E tests locate the page's switches and checkboxes by these (constitution
// 11.2, 11.3).
void main() {
  late MockAdministrationSettingsNotifier mockNotifier;

  mockDependencyRegister();

  setUp(() {
    final state =
        AdministrationSettingsState.fromMap(administrationSettingsTestState);
    mockNotifier = MockAdministrationSettingsNotifier();
    when(mockNotifier.build()).thenReturn(state);
    when(mockNotifier.fetch(any)).thenAnswer((_) async => state);
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(testableSingleRoute(
      child: const AdministrationSettingsView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [
        administrationSettingsProvider.overrideWith(() => mockNotifier),
      ],
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a test turns UPnP off and lets users configure it',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final found = identifierCounts(_ids);
    await tester.tap(find.bySemanticsIdentifier('administration-upnp'));
    await tester.pumpAndSettle();
    // The checkbox's node is the box and its text, and the text takes no
    // tap, so the test performs the node's tap, as a browser click does.
    tester.semantics.tap(find.semantics.byPredicate(
        (node) => node.identifier == 'administration-upnp-users-configure'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    verify(mockNotifier.setUPnPEnabled(false)).called(1);
    verify(mockNotifier.setCanUsersConfigure(false)).called(1);
  });

  // A checkbox and its text are one node, which a screen reader announces by
  // the translated text, not by a test string.
  testWidgets('a checkbox is announced by its text', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final label = tester
        .getSemantics(
            find.bySemanticsIdentifier('administration-upnp-users-configure'))
        .label;
    semantics.dispose();

    expect(label, 'Allow users to configure');
  });
}
