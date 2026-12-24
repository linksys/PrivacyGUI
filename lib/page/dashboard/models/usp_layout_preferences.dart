import 'dart:convert';
import 'package:equatable/equatable.dart';
import 'package:privacy_gui/page/dashboard/models/dashboard_style.dart';
import 'package:privacy_gui/page/dashboard/models/display_mode.dart';
import 'package:privacy_gui/page/dashboard/models/grid_widget_config.dart';
import 'usp_dashboard_preset.dart';
import 'usp_widget_specs.dart';

/// USP Dashboard layout preferences.
///
/// - [useCustomLayout] = false: grid locked to default layout, no editing.
/// - [useCustomLayout] = true: user can enter edit mode to customise.
class UspLayoutPreferences extends Equatable {
  final bool useCustomLayout;
  final Map<String, GridWidgetConfig> widgetConfigs;

  /// The currently selected preset, or null if none has been chosen yet.
  final UspDashboardPreset? selectedPreset;

  /// Whether the user has seen (and dismissed) the preset selection dialog.
  final bool hasSeenPresetDialog;

  /// How the dashboard is shown: the card grid, or Live (#2145).
  final DashboardStyle style;

  const UspLayoutPreferences({
    this.useCustomLayout = true,
    this.widgetConfigs = const {},
    this.selectedPreset,
    this.hasSeenPresetDialog = false,
    this.style = DashboardStyle.grid,
  });

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  GridWidgetConfig getConfig(String widgetId) {
    return widgetConfigs[widgetId] ?? _defaultConfig(widgetId);
  }

  DisplayMode getMode(String widgetId) => getConfig(widgetId).displayMode;

  bool isVisible(String widgetId) => getConfig(widgetId).visible;

  List<GridWidgetConfig> get orderedVisibleWidgets {
    final allConfigs =
        UspWidgetSpecs.all.map((spec) => getConfig(spec.id)).toList();
    final visible = allConfigs.where((c) => c.visible).toList();
    visible.sort((a, b) => a.order.compareTo(b.order));
    return visible;
  }

  List<GridWidgetConfig> get allWidgetsOrdered {
    final allConfigs =
        UspWidgetSpecs.all.map((spec) => getConfig(spec.id)).toList();
    allConfigs.sort((a, b) => a.order.compareTo(b.order));
    return allConfigs;
  }

  // ---------------------------------------------------------------------------
  // Setters (immutable)
  // ---------------------------------------------------------------------------

  UspLayoutPreferences updateConfig(GridWidgetConfig config) {
    return UspLayoutPreferences(
      useCustomLayout: useCustomLayout,
      widgetConfigs: {...widgetConfigs, config.widgetId: config},
      selectedPreset: selectedPreset,
      hasSeenPresetDialog: hasSeenPresetDialog,
      style: style,
    );
  }

  UspLayoutPreferences toggleCustomLayout(bool enabled) {
    return UspLayoutPreferences(
      useCustomLayout: enabled,
      widgetConfigs: widgetConfigs,
      selectedPreset: selectedPreset,
      hasSeenPresetDialog: hasSeenPresetDialog,
      style: style,
    );
  }

  UspLayoutPreferences setMode(String widgetId, DisplayMode mode) {
    final config = getConfig(widgetId);
    return updateConfig(config.copyWith(displayMode: mode));
  }

  UspLayoutPreferences setVisibility(String widgetId, bool visible) {
    final config = getConfig(widgetId);
    return updateConfig(config.copyWith(visible: visible));
  }

  UspLayoutPreferences withPreset(UspDashboardPreset preset) {
    return UspLayoutPreferences(
      useCustomLayout: useCustomLayout,
      widgetConfigs: widgetConfigs,
      selectedPreset: preset,
      hasSeenPresetDialog: true,
      style: style,
    );
  }

  UspLayoutPreferences withPresetDialogSeen() {
    return UspLayoutPreferences(
      useCustomLayout: useCustomLayout,
      widgetConfigs: widgetConfigs,
      selectedPreset: selectedPreset,
      hasSeenPresetDialog: true,
      style: style,
    );
  }

  /// The same preferences shown as [style] (#2145). The grid's arrangement is
  /// left as it is, so switching back finds every card where it was.
  UspLayoutPreferences withStyle(DashboardStyle style) {
    return UspLayoutPreferences(
      useCustomLayout: useCustomLayout,
      widgetConfigs: widgetConfigs,
      selectedPreset: selectedPreset,
      hasSeenPresetDialog: hasSeenPresetDialog,
      style: style,
    );
  }

  // ---------------------------------------------------------------------------
  // Default
  // ---------------------------------------------------------------------------

  static GridWidgetConfig _defaultConfig(String widgetId) {
    final spec = UspWidgetSpecs.getById(widgetId);
    final defaultOrder = spec != null ? UspWidgetSpecs.all.indexOf(spec) : 0;
    return GridWidgetConfig(
      widgetId: widgetId,
      order: defaultOrder,
    );
  }

  // ---------------------------------------------------------------------------
  // JSON
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() => {
        'useCustomLayout': useCustomLayout,
        'widgetConfigs': widgetConfigs.map(
          (k, v) => MapEntry(k, v.toJson()),
        ),
        if (selectedPreset != null) 'selectedPreset': selectedPreset!.name,
        'hasSeenPresetDialog': hasSeenPresetDialog,
        'style': style.name,
      };

  factory UspLayoutPreferences.fromJson(Map<String, dynamic> json) {
    final useCustomLayout = json['useCustomLayout'] as bool? ?? true;
    final hasSeenPresetDialog = json['hasSeenPresetDialog'] as bool? ?? false;
    final presetName = json['selectedPreset'] as String?;
    UspDashboardPreset? preset;
    if (presetName != null) {
      preset = UspDashboardPreset.values
          .cast<UspDashboardPreset?>()
          .firstWhere((e) => e!.name == presetName, orElse: () => null);
    }

    // Missing (a preference stored before #2145) or a name this build does not
    // know both read as the grid, which is what the user saw before Live existed.
    final styleName = json['style'] as String?;
    final style = DashboardStyle.values.firstWhere(
      (s) => s.name == styleName,
      orElse: () => DashboardStyle.grid,
    );

    final configsJson = json['widgetConfigs'] as Map<String, dynamic>?;

    if (configsJson != null) {
      final configs = <String, GridWidgetConfig>{};
      for (final entry in configsJson.entries) {
        try {
          configs[entry.key] = GridWidgetConfig.fromJson(
            entry.value as Map<String, dynamic>,
          );
        } catch (_) {
          // Ignore invalid entries
        }
      }
      return UspLayoutPreferences(
        useCustomLayout: useCustomLayout,
        widgetConfigs: configs,
        selectedPreset: preset,
        hasSeenPresetDialog: hasSeenPresetDialog,
        style: style,
      );
    }

    return UspLayoutPreferences(
      useCustomLayout: useCustomLayout,
      selectedPreset: preset,
      hasSeenPresetDialog: hasSeenPresetDialog,
      style: style,
    );
  }

  factory UspLayoutPreferences.fromJsonString(String jsonString) {
    try {
      return UspLayoutPreferences.fromJson(
        jsonDecode(jsonString) as Map<String, dynamic>,
      );
    } catch (_) {
      return const UspLayoutPreferences();
    }
  }

  String toJsonString() => jsonEncode(toJson());

  @override
  List<Object?> get props => [
        useCustomLayout,
        widgetConfigs,
        selectedPreset,
        hasSeenPresetDialog,
        style,
      ];
}
