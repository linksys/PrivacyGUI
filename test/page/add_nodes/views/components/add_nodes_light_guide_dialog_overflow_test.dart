@Tags(['layout-gate', 'overflow'])
library;

// The add-nodes light guide (#2022) and the intro link that opens it, swept at
// the narrowest supported screen and a desktop one × all 26 locales. The cells
// are declared through `runOverflowSweep`; what the family measures in each,
// and why, is in `test/layout_gate/families/add_nodes_light_guide_family.dart`.
//
// The test after the sweep is about the link's E2E anchor, and it lives here
// because it needs this file's real fonts: under the test font every glyph is
// as wide as it is tall, which makes the label about twice its real width.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../../layout_gate/families/add_nodes_light_guide_family.dart';
import '../../../../layout_gate/surface.dart';
import '../../../../layout_gate/sweep.dart';
import '../../../../util/app_test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  runOverflowSweep(
    family: const AddNodesLightGuideFamily(),
    expectedCellCount: 52, // 2 screen widths × 26 locales
  );

  // An E2E click on an identifier lands at the centre of its node. The link is
  // text, and only the text opens the guide, so the anchor must be the label's
  // own width: on a desktop screen the column is far wider than the label.
  testWidgets(
      'on a desktop screen a tap at the centre of the link anchor opens the '
      'guide', (tester) async {
    final handle = tester.ensureSemantics();
    await setLayoutSurface(tester, Size(kLightGuideScreenWidths.last, 900));
    await tester.pumpWidget(lightGuideHost(const Locale('en')));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsIdentifier('add-nodes-light-guide'));
    // Not pumpAndSettle: the guide's pulsing dots never settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AppDialog), findsOneWidget);
    handle.dispose();
  });
}
