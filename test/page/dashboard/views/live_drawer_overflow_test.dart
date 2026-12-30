@Tags(['layout-gate', 'overflow'])
library;

import 'package:flutter_test/flutter_test.dart';

import '../../../layout_gate/families/live_drawer_family.dart';
import '../../../layout_gate/sweep.dart';
import '../../../util/app_test_fonts.dart';

/// Live's drawer of global functions (#2202). What the family measures, and
/// why no other suite does, is in `live_drawer_family.dart`.
void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

  // Three drawers at one width and the rail at two heights, in 26 locales.
  runOverflowSweep(family: LiveDrawerFamily(), expectedCellCount: 130);
}
