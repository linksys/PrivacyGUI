import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/dashboard/models/dashboard_style.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_edit_mode_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_preferences_provider.dart';

/// Whether the dashboard is shown as Live (#2145) rather than the grid: Live
/// is chosen, and the grid is not being edited, as Live has no edit mode.
///
/// One answer for the three places that ask: the dashboard, which draws the
/// map or the grid; its page, which draws no top bar over the map; and the
/// shell, which draws no bottom navigation under it (#2202).
final dashboardShowsLiveProvider = Provider<bool>(
  (ref) =>
      ref.watch(uspLayoutPreferencesProvider.select((p) => p.style)) ==
          DashboardStyle.live &&
      !ref.watch(dashboardEditModeProvider.select((s) => s.isEditing)),
);
