@Tags(['layout-gate', 'overflow'])
library;

// The restart dialog (#2021), swept in its three states at the narrowest
// supported screen and a desktop one × all 26 locales. The cells are declared
// through `runOverflowSweep`; what the family measures in each, and why, is in
// `test/layout_gate/families/node_restart_dialog_family.dart`.

import 'package:flutter_test/flutter_test.dart';

import '../../../layout_gate/families/node_restart_dialog_family.dart';
import '../../../layout_gate/sweep.dart';
import '../../../util/app_test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  runOverflowSweep(
    family: const NodeRestartDialogFamily(),
    expectedCellCount: 156, // 3 scenes × 2 screen widths × 26 locales
  );
}
