@Tags(['layout-gate', 'overflow'])
library;

import 'package:flutter_test/flutter_test.dart';

import '../../../layout_gate/families/live_protection_family.dart';
import '../../../layout_gate/sweep.dart';
import '../../../util/app_test_fonts.dart';

/// Live's MAC filter surfaces (#2180, criterion 8): the protection popup, the
/// confirmations, and a Wi‑Fi device's menu. What the family measures, and why
/// no other suite does, is in `live_protection_family.dart`.
void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

  // Seven surfaces at two widths and two at one, in 26 locales.
  runOverflowSweep(family: LiveProtectionFamily(), expectedCellCount: 416);
}
