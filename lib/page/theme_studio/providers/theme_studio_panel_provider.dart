import 'package:flutter_riverpod/flutter_riverpod.dart';

/// UI state for the Demo App (non-persistent).
class ThemeStudioPanelState {
  final bool isThemePanelOpen;

  const ThemeStudioPanelState({this.isThemePanelOpen = false});

  ThemeStudioPanelState copyWith({bool? isThemePanelOpen}) {
    return ThemeStudioPanelState(
      isThemePanelOpen: isThemePanelOpen ?? this.isThemePanelOpen,
    );
  }
}

class ThemeStudioPanelNotifier extends StateNotifier<ThemeStudioPanelState> {
  ThemeStudioPanelNotifier() : super(const ThemeStudioPanelState());

  void toggleThemePanel() {
    state = state.copyWith(isThemePanelOpen: !state.isThemePanelOpen);
  }

  void setThemePanelOpen(bool isOpen) {
    state = state.copyWith(isThemePanelOpen: isOpen);
  }
}

final themeStudioPanelProvider =
    StateNotifierProvider<ThemeStudioPanelNotifier, ThemeStudioPanelState>(
        (ref) {
  return ThemeStudioPanelNotifier();
});
