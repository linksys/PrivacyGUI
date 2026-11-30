import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ports/views/widgets/protocol_utils.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../../common/di.dart';
import '../../../../../../common/semantics_identifiers.dart';
import '../../../../../../common/testable_router.dart';

void main() {
  group('protocolIdentifierKey', () {
    // The JNAP value, never the translated title getProtocolTitle gives.
    test('is the protocol\'s JNAP value in lower case', () {
      expect(protocolIdentifierKey('TCP'), 'tcp');
      expect(protocolIdentifierKey('UDP'), 'udp');
      expect(protocolIdentifierKey('Both'), 'both');
    });
  });

  // E2E tests locate the modal's controls by these (constitution 11.2, 11.3).
  // Another sub-issue's page may show the modal, so its identifiers are fixed
  // and named after it (issue #1937, Rules).
  group('showSelectProtocolModal identifiers', () {
    mockDependencyRegister();

    Future<Future<String?> Function()> pumpOpener(WidgetTester tester) async {
      late BuildContext opener;
      await tester.pumpWidget(testableSingleRoute(
        child: Builder(builder: (context) {
          opener = context;
          return const SizedBox.shrink();
        }),
        locale: const Locale('en'),
        config: LinksysRouteConfig(noNaviRail: true),
      ));
      await tester.pumpAndSettle();
      return () => showSelectProtocolModal(opener, 'TCP');
    }

    const ids = [
      'protocol-select',
      'protocol-select-item-tcp',
      'protocol-select-item-udp',
      'protocol-select-item-both',
      'protocol-select-cancel',
      'protocol-select-ok',
    ];

    testWidgets('a test picks a protocol by identifiers', (tester) async {
      final semantics = tester.ensureSemantics();
      final open = await pumpOpener(tester);

      final result = open();
      await tester.pumpAndSettle();
      final found = identifierCounts(ids);
      await tester.tap(find.bySemanticsIdentifier('protocol-select-item-udp'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('protocol-select-ok'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      expect(await result, 'UDP');
    });

    testWidgets('cancel closes the modal with no protocol', (tester) async {
      final semantics = tester.ensureSemantics();
      final open = await pumpOpener(tester);

      final result = open();
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('protocol-select-cancel'));
      await tester.pumpAndSettle();
      final left = identifierCounts(ids);
      semantics.dispose();

      expect(left.values, everyElement(0), reason: '$left');
      expect(await result, isNull);
    });
  });
}
