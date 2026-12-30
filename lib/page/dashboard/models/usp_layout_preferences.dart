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

  /// Whether Live's menu is pinned on a desktop, collapsed to an icon rail
  /// beside the map (#2202). Below a desktop the menu opens from its button
  /// either way.
  final bool liveMenuPinned;

  const UspLayoutPreferences({
    this.useCustomLayout = true,
    this.widgetConfigs = const {},
    this.selectedPreset,
    this.hasSeenPresetDialog = false,
    this.style = DashboardStyle.grid,
    this.liveMenuPinned = false,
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

  UspLayoutPreferences updateConfig(GridWidgetConfig config) =>
      _copyWith(widgetConfigs: {...widgetConfigs, config.widgetId: config});

  UspLayoutPreferences toggleCustomLayout(bool enabled) =>
      _copyWith(useCustomLayout: enabled);

  UspLayoutPreferences setMode(String widgetId, DisplayMode mode) {
    final config = getConfig(widgetId);
    return updateConfig(config.copyWith(displayMode: mode));
  }

  UspLayoutPreferences setVisibility(String widgetId, bool visible) {
    final config = getConfig(widgetId);
    return updateConfig(config.copyWith(visible: visible));
  }

  UspLayoutPreferences withPreset(UspDashboardPreset preset) =>
      _copyWith(selectedPreset: preset, hasSeenPresetDialog: true);

  UspLayoutPreferences withPresetDialogSeen() =>
      _copyWith(hasSeenPresetDialog: true);

  /// The same preferences shown as [style] (#2145). The grid's arrangement is
  /// left as it is, so switching back finds every card where it was.
  UspLayoutPreferences withStyle(DashboardStyle style) =>
      _copyWith(style: style);

  /// The same preferences with Live's menu pinned or not (#2202).
  UspLayoutPreferences withLiveMenuPinned(bool pinned) =>
      _copyWith(liveMenuPinned: pinned);

  /// These preferences with the fields given changed and every other one
  /// kept, so a field added later cannot be dropped by a setter that forgot
  /// it. No setter clears [selectedPreset], so a null keeps it too.
  UspLayoutPreferences _copyWith({
    bool? useCustomLayout,
    Map<String, GridWidgetConfig>? widgetConfigs,
    UspDashboardPreset? selectedPreset,
    bool? hasSeenPresetDialog,
    DashboardStyle? style,
    bool? liveMenuPinned,
  }) =>
      UspLayoutPreferences(
        useCustomLayout: useCustomLayout ?? this.useCustomLayout,
        widgetConfigs: widgetConfigs ?? this.widgetConfigs,
        selectedPreset: selectedPreset ?? this.selectedPreset,
        hasSeenPresetDialog: hasSeenPresetDialog ?? this.hasSeenPresetDialog,
        style: style ?? this.style,
        liveMenuPinned: liveMenuPinned ?? this.liveMenuPinned,
      );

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
        'liveMenuPinned': liveMenuPinned,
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

    // Missing (stored before #2202) reads as not pinned.
    final liveMenuPinned = json['liveMenuPinned'] as bool? ?? false;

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
        liveMenuPinned: liveMenuPinned,
      );
    }

    return UspLayoutPreferences(
      useCustomLayout: useCustomLayout,
      selectedPreset: preset,
      hasSeenPresetDialog: hasSeenPresetDialog,
      style: style,
      liveMenuPinned: liveMenuPinned,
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
        liveMenuPinned,
      ];
}
