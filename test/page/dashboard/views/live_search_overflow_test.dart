@Tags(['layout-gate', 'overflow'])
library;

import 'package:flutter_test/flutter_test.dart';

import '../../../layout_gate/families/live_search_family.dart';
import '../../../layout_gate/sweep.dart';
import '../../../util/app_test_fonts.dart';

/// The top of Live's panel, its filter and the list a search makes (#2153). What the
/// family measures, and why no other suite does, is in `live_search_family.dart`.
void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

  // Four surfaces at two widths each, and the top row at four, in 26
  // locales.
  runOverflowSweep(family: LiveSearchFamily(), expectedCellCount: 312);
}
