@Tags(['layout-gate', 'overflow'])
library;

// The node light dialog (#1900) at the narrowest supported screen and a
// desktop one, in every locale: no overflow, no text cut off, no word broken.
// The family is `test/layout_gate/families/night_mode_dialog_family.dart`.

import 'package:flutter_test/flutter_test.dart';

import '../../../layout_gate/families/night_mode_dialog_family.dart';
import '../../../layout_gate/sweep.dart';
import '../../../util/app_test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  runOverflowSweep(
    family: const NightModeDialogFamily(),
    expectedCellCount: 52, // 2 screen widths × 26 locales
  );
}
