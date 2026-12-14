import 'package:equatable/equatable.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';

/// The three choices of the network-wide light setting (#1900, REQ-9c).
enum NightModeChoice {
  /// Night mode off: the lights behave normally all day (`Enable=false`).
  on,

  /// The lights dark all day (`Enable=true`, every range `000000`).
  off,

  /// The lights dark in one window every day (`Enable=true`).
  scheduled,
}

/// One dark window in whole hours of the router's local time.
///
/// The lights are dark from [startHour] up to [endHour]; [endHour] 0 is
/// midnight. A window with [startHour] after [endHour] crosses midnight.
/// [startHour] never equals [endHour]: that window would be empty, or the
/// whole day, which is [NightModeChoice.off].
class NightModeWindow extends Equatable with DiagnosticLoggable {
  const NightModeWindow(this.startHour, this.endHour)
      : assert(startHour >= 0 && startHour < 24),
        assert(endHour >= 0 && endHour < 24),
        assert(startHour != endHour);

  /// 8 PM to 8 AM, 1.0's only window and REQ-9c's default.
  static const byDefault = NightModeWindow(20, 8);

  final int startHour;
  final int endHour;

  /// Whether the lights are dark during hour [hour] (0–23).
  bool isDarkAt(int hour) => startHour < endHour
      ? hour >= startHour && hour < endHour
      : hour >= startHour || hour < endHour;

  @override
  Map<String, Object?> get namedProps => {
        'startHour': startHour,
        'endHour': endHour,
      };
}

/// The light setting as the user sees and edits it.
class NightModeSetting extends Equatable with DiagnosticLoggable {
  const NightModeSetting.on({this.window}) : choice = NightModeChoice.on;

  const NightModeSetting.off()
      : choice = NightModeChoice.off,
        window = null;

  const NightModeSetting.scheduled(NightModeWindow this.window)
      : choice = NightModeChoice.scheduled;

  /// Scheduled, on a schedule that is not one window: two dark windows, say,
  /// or no dark hour at all. Saving replaces it.
  const NightModeSetting.unrepresentable()
      : choice = NightModeChoice.scheduled,
        window = null;

  final NightModeChoice choice;

  /// [NightModeChoice.scheduled]'s window, null when the schedule is not one
  /// window. With [NightModeChoice.on], the window the stored ranges hold, if
  /// they hold one, so switching to Scheduled can start from it.
  final NightModeWindow? window;

  /// What [light] holds, read as one of the three choices.
  ///
  /// Enabled with every hour dark is Off, and enabled with the dark hours in
  /// one run, across midnight or not, is Scheduled with that window. Anything
  /// else enabled is [NightModeSetting.unrepresentable].
  factory NightModeSetting.of(NightModeLightUIModel light) {
    final dark = darkHoursOf(light.ranges);
    final window = dark == null ? null : _windowOf(dark);
    if (!light.enabled) return NightModeSetting.on(window: window);
    if (dark != null && dark.every((d) => d)) {
      return const NightModeSetting.off();
    }
    return window == null
        ? const NightModeSetting.unrepresentable()
        : NightModeSetting.scheduled(window);
  }

  /// The 24 hours this setting keeps dark, or null for On, which keeps none
  /// dark whatever the ranges say, and for an unrepresentable schedule.
  List<bool>? get darkHours => switch (choice) {
        NightModeChoice.on => null,
        NightModeChoice.off => List.filled(24, true),
        NightModeChoice.scheduled => window == null
            ? null
            : [for (var h = 0; h < 24; h++) window!.isDarkAt(h)],
      };

  @override
  Map<String, Object?> get namedProps => {
        'choice': choice,
        'window': window,
      };
}

/// One range to write: its colour and its length in hours.
typedef NightModeRange = ({bool dark, int hours});

const _msPerHour = 3600000;

/// Whether each hour 0–23 is dark under [ranges], which run in order from
/// 00:00. Null when they are not a schedule the firmware accepts: a length
/// that is not a whole number of hours above 0, or a total other than 24 h.
List<bool>? darkHoursOf(List<NightModeRangeUIModel> ranges) {
  final dark = <bool>[];
  for (final range in ranges) {
    if (range.durationMs <= 0 || range.durationMs % _msPerHour != 0) {
      return null;
    }
    dark.addAll(List.filled(range.durationMs ~/ _msPerHour, range.isDark));
  }
  return dark.length == 24 ? dark : null;
}

/// The one window [dark] holds, or null when its dark hours are not one run:
/// none, all of them, or more than one run.
NightModeWindow? _windowOf(List<bool> dark) {
  final starts = [
    for (var h = 0; h < 24; h++)
      if (dark[h] && !dark[(h + 23) % 24]) h,
  ];
  if (starts.length != 1) return null;
  final start = starts.single;
  var end = start;
  while (dark[end]) {
    end = (end + 1) % 24;
  }
  return NightModeWindow(start, end);
}

/// [target] laid out as exactly [count] ranges from 00:00, each at least one
/// hour, or null when it cannot be: fewer ranges than the window needs, or
/// more than 24.
///
/// A window that does not touch midnight needs three ranges (lit, dark,
/// lit), one that starts or ends at midnight two, and Off one. The firmware
/// cannot add or remove ranges, so the rest are made by splitting the longest
/// range into two of the same colour, which the firmware accepts.
List<NightModeRange>? rangesFor(NightModeSetting target, int count) {
  final dark = target.darkHours;
  if (dark == null || count < 1 || count > 24) return null;
  final ranges = <NightModeRange>[];
  for (final isDark in dark) {
    if (ranges.isNotEmpty && ranges.last.dark == isDark) {
      ranges.last = (dark: isDark, hours: ranges.last.hours + 1);
    } else {
      ranges.add((dark: isDark, hours: 1));
    }
  }
  if (ranges.length > count) return null;
  while (ranges.length < count) {
    var longest = 0;
    for (var i = 1; i < ranges.length; i++) {
      if (ranges[i].hours > ranges[longest].hours) longest = i;
    }
    final split = ranges[longest];
    final first = split.hours ~/ 2;
    ranges.replaceRange(longest, longest + 1, [
      (dark: split.dark, hours: split.hours - first),
      (dark: split.dark, hours: first),
    ]);
  }
  return ranges;
}
