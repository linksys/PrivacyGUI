import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';

NightModeLightUIModel light(bool enabled, List<NightModeRange> ranges) =>
    NightModeLightUIModel(enabled: enabled, ranges: [
      for (final r in ranges)
        NightModeRangeUIModel(isDark: r.dark, durationMs: r.hours * 3600000),
    ]);

const dark = true;
const lit = false;

void main() {
  group('NightModeWindow', () {
    test('a window across midnight is dark on both sides of it', () {
      const w = NightModeWindow(20, 8);
      expect([
        for (var h = 0; h < 24; h++)
          if (w.isDarkAt(h)) h
      ], [
        0,
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        20,
        21,
        22,
        23
      ]);
    });

    test('a window that ends at midnight is dark to the end of the day', () {
      const w = NightModeWindow(22, 0);
      expect([
        for (var h = 0; h < 24; h++)
          if (w.isDarkAt(h)) h
      ], [
        22,
        23
      ]);
    });

    test('a window within one day', () {
      const w = NightModeWindow(1, 6);
      expect([
        for (var h = 0; h < 24; h++)
          if (w.isDarkAt(h)) h
      ], [
        1,
        2,
        3,
        4,
        5
      ]);
    });
  });

  group('NightModeSetting.of', () {
    test('disabled is On, keeping the stored window to start from', () {
      final s = NightModeSetting.of(light(false, const [
        (dark: dark, hours: 8),
        (dark: lit, hours: 12),
        (dark: dark, hours: 4),
      ]));
      expect(s, const NightModeSetting.on(window: NightModeWindow(20, 8)));
    });

    test('disabled with no single window is On with no window', () {
      final s = NightModeSetting.of(light(false, const [
        (dark: dark, hours: 2),
        (dark: lit, hours: 10),
        (dark: dark, hours: 2),
        (dark: lit, hours: 10),
      ]));
      expect(s, const NightModeSetting.on());
    });

    test('the default schedule enabled is Scheduled 20 to 8', () {
      final s = NightModeSetting.of(light(true, const [
        (dark: dark, hours: 8),
        (dark: lit, hours: 12),
        (dark: dark, hours: 4),
      ]));
      expect(s, const NightModeSetting.scheduled(NightModeWindow(20, 8)));
    });

    test('a window that does not cross midnight', () {
      final s = NightModeSetting.of(light(true, const [
        (dark: lit, hours: 1),
        (dark: dark, hours: 5),
        (dark: lit, hours: 18),
      ]));
      expect(s, const NightModeSetting.scheduled(NightModeWindow(1, 6)));
    });

    test('adjacent ranges of one colour read as one window', () {
      final s = NightModeSetting.of(light(true, const [
        (dark: dark, hours: 3),
        (dark: dark, hours: 3),
        (dark: lit, hours: 18),
      ]));
      expect(s, const NightModeSetting.scheduled(NightModeWindow(0, 6)));
    });

    test('a window that ends at midnight', () {
      final s = NightModeSetting.of(light(true, const [
        (dark: lit, hours: 12),
        (dark: lit, hours: 10),
        (dark: dark, hours: 2),
      ]));
      expect(s, const NightModeSetting.scheduled(NightModeWindow(22, 0)));
    });

    test('every range dark is Off', () {
      final s = NightModeSetting.of(light(true, const [
        (dark: dark, hours: 8),
        (dark: dark, hours: 12),
        (dark: dark, hours: 4),
      ]));
      expect(s, const NightModeSetting.off());
    });

    test('two dark windows are unrepresentable', () {
      final s = NightModeSetting.of(light(true, const [
        (dark: dark, hours: 2),
        (dark: lit, hours: 10),
        (dark: dark, hours: 2),
        (dark: lit, hours: 10),
      ]));
      expect(s, const NightModeSetting.unrepresentable());
    });

    test('enabled with no dark hour is unrepresentable', () {
      final s = NightModeSetting.of(light(true, const [
        (dark: lit, hours: 8),
        (dark: lit, hours: 16),
      ]));
      expect(s, const NightModeSetting.unrepresentable());
    });

    test('ranges that do not add up to 24 h are unrepresentable', () {
      final s = NightModeSetting.of(light(true, const [
        (dark: dark, hours: 8),
        (dark: lit, hours: 12),
      ]));
      expect(s, const NightModeSetting.unrepresentable());
    });

    test('a range that is not whole hours is unrepresentable', () {
      final s = NightModeSetting.of(const NightModeLightUIModel(
        enabled: true,
        ranges: [
          NightModeRangeUIModel(isDark: true, durationMs: 1800000),
          NightModeRangeUIModel(isDark: false, durationMs: 84600000),
        ],
      ));
      expect(s, const NightModeSetting.unrepresentable());
    });
  });

  group('rangesFor', () {
    test('the default 20 to 8 in the default three ranges', () {
      expect(
          rangesFor(
              const NightModeSetting.scheduled(NightModeWindow(20, 8)), 3),
          const [
            (dark: dark, hours: 8),
            (dark: lit, hours: 12),
            (dark: dark, hours: 4),
          ]);
    });

    test('a window within one day in three ranges', () {
      expect(
          rangesFor(const NightModeSetting.scheduled(NightModeWindow(1, 6)), 3),
          const [
            (dark: lit, hours: 1),
            (dark: dark, hours: 5),
            (dark: lit, hours: 18),
          ]);
    });

    test('a window starting at midnight splits the longest range', () {
      expect(
          rangesFor(const NightModeSetting.scheduled(NightModeWindow(0, 6)), 3),
          const [
            (dark: dark, hours: 6),
            (dark: lit, hours: 9),
            (dark: lit, hours: 9),
          ]);
    });

    test('a window ending at midnight in three ranges', () {
      expect(
          rangesFor(
              const NightModeSetting.scheduled(NightModeWindow(22, 0)), 3),
          const [
            (dark: lit, hours: 11),
            (dark: lit, hours: 11),
            (dark: dark, hours: 2),
          ]);
    });

    test('Off in three ranges', () {
      expect(rangesFor(const NightModeSetting.off(), 3), const [
        (dark: dark, hours: 6),
        (dark: dark, hours: 6),
        (dark: dark, hours: 12),
      ]);
    });

    test('more ranges than the window needs are split until they fit', () {
      final ranges = rangesFor(
          const NightModeSetting.scheduled(NightModeWindow(20, 8)), 5)!;

      expect(ranges, hasLength(5));
      expect(ranges.fold<int>(0, (sum, r) => sum + r.hours), 24);
      expect(ranges.every((r) => r.hours >= 1), isTrue);
      expect(NightModeSetting.of(light(true, ranges)),
          const NightModeSetting.scheduled(NightModeWindow(20, 8)));
    });

    test('24 ranges are one hour each', () {
      final ranges = rangesFor(const NightModeSetting.off(), 24)!;
      expect(ranges.every((r) => r.hours == 1 && r.dark), isTrue);
    });

    test('fewer ranges than the window needs cannot express it', () {
      expect(
          rangesFor(const NightModeSetting.scheduled(NightModeWindow(1, 6)), 2),
          isNull);
    });

    test('nothing for On, an unrepresentable schedule or a bad count', () {
      expect(rangesFor(const NightModeSetting.on(), 3), isNull);
      expect(rangesFor(const NightModeSetting.unrepresentable(), 3), isNull);
      expect(rangesFor(const NightModeSetting.off(), 0), isNull);
      expect(rangesFor(const NightModeSetting.off(), 25), isNull);
    });

    test('every window reads back as itself in three ranges', () {
      for (var s = 0; s < 24; s++) {
        for (var e = 0; e < 24; e++) {
          if (s == e) continue;
          final target = NightModeSetting.scheduled(NightModeWindow(s, e));
          final ranges = rangesFor(target, 3);
          expect(ranges, isNotNull, reason: '$s→$e');
          expect(NightModeSetting.of(light(true, ranges!)), target,
              reason: '$s→$e');
        }
      }
    });
  });
}
