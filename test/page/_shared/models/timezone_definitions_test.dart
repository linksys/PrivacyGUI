import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/time_settings_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/timezone_definitions.dart';
import 'package:privacy_gui/page/_shared/models/timezone_info.dart';

void main() {
  group('kTimeZoneDefinitions', () {
    test('contains exactly 39 entries', () {
      expect(kTimeZoneDefinitions.length, 39);
    });

    test('all timeZoneIDs are unique', () {
      final ids = kTimeZoneDefinitions.map((tz) => tz.timeZoneID).toSet();
      expect(ids.length, kTimeZoneDefinitions.length);
    });

    test('sorted by utcOffsetMinutes ascending', () {
      for (int i = 1; i < kTimeZoneDefinitions.length; i++) {
        expect(
          kTimeZoneDefinitions[i].utcOffsetMinutes,
          greaterThanOrEqualTo(kTimeZoneDefinitions[i - 1].utcOffsetMinutes),
          reason:
              '${kTimeZoneDefinitions[i].timeZoneID} should come after ${kTimeZoneDefinitions[i - 1].timeZoneID}',
        );
      }
    });

    test('non-DST timezones have posixWithDST == posixNoDST', () {
      for (final tz in kTimeZoneDefinitions.where((tz) => !tz.observesDST)) {
        expect(tz.posixWithDST, tz.posixNoDST,
            reason: '${tz.timeZoneID} (no DST) should have matching POSIX');
      }
    });

    test('DST timezones have posixWithDST != posixNoDST', () {
      for (final tz in kTimeZoneDefinitions.where((tz) => tz.observesDST)) {
        expect(tz.posixWithDST, isNot(tz.posixNoDST),
            reason: '${tz.timeZoneID} (DST) should have different POSIX');
      }
    });

    test('DST count is 15, non-DST count is 24', () {
      final dstCount =
          kTimeZoneDefinitions.where((tz) => tz.observesDST).length;
      expect(dstCount, 15);
      expect(kTimeZoneDefinitions.length - dstCount, 24);
    });
  });

  group('matchTimezone', () {
    test('matches by timeZoneID', () {
      final result = matchTimezone('PST8');
      expect(result, isNotNull);
      expect(result!.timeZoneID, 'PST8');
    });

    test('matches by posixNoDST', () {
      final result = matchTimezone('UTC8');
      expect(result, isNotNull);
      expect(result!.utcOffsetMinutes, -480);
    });

    test('posixNoDST match prefers non-DST entry over DST entry', () {
      // UTC5 is shared by EST5 (DST) and EST5-NO-DST (no DST).
      // A bare "UTC5" string has no DST rules, so should match non-DST.
      final result = matchTimezone('UTC5');
      expect(result, isNotNull);
      expect(result!.observesDST, isFalse);
      expect(result.timeZoneID, 'EST5-NO-DST');
    });

    test('matches by posixWithDST', () {
      final result = matchTimezone('PST8PDT,M3.2.0/02:00,M11.1.0/02:00');
      expect(result, isNotNull);
      expect(result!.timeZoneID, 'PST8');
    });

    test('returns null for unknown string', () {
      expect(matchTimezone('UNKNOWN_TZ'), isNull);
    });

    test('matches fractional offset UTC-5:30', () {
      final result = matchTimezone('UTC-5:30');
      expect(result, isNotNull);
      expect(result!.timeZoneID, 'IST-05:30-NO-DST');
    });

    test('matches CST-8 by timeZoneID (not in definitions as ID)', () {
      final result = matchTimezone('CST-8');
      expect(result, isNull);
    });
  });

  // #1609. `matchTimezone` reads a POSIX string, which is a clock rule and not
  // an identity, so it cannot tell two zones sharing one rule apart. The zone
  // *name* can: it is what we now write, and the device hands it straight back.
  group('matchByZoneName', () {
    test('resolves the zone the user actually chose', () {
      expect(matchByZoneName('Asia/Singapore')?.timeZoneID, 'SGT-8-NO-DST');
      expect(matchByZoneName('Asia/Hong_Kong')?.timeZoneID, 'HKT-8-NO-DST');
    });

    test('tells apart the pair no POSIX string can', () {
      // Both zones are GMT+8 with no DST, so both used to store `UTC-8` and
      // both came back as Hong Kong.
      final sg = matchByZoneName('Asia/Singapore');
      final hk = matchByZoneName('Asia/Hong_Kong');
      expect(sg, isNotNull);
      expect(hk, isNotNull);
      expect(sg!.timeZoneID, isNot(hk!.timeZoneID));
      expect(sg.posixNoDST, hk.posixNoDST,
          reason:
              'the legacy strings really were identical — that was the bug');
    });

    test('is null for an empty name', () {
      expect(matchByZoneName(''), isNull);
    });

    test('is null for a name no entry of ours claims', () {
      // A real IANA zone, and one the device offers, but outside our 39.
      expect(matchByZoneName('Europe/Dublin'), isNull);
    });

    test('every ianaName is unique across the table', () {
      final names = kTimeZoneDefinitions
          .map((tz) => tz.ianaName)
          .whereType<String>()
          .toList();
      expect(names.length, 36);
      expect(names.toSet().length, names.length,
          reason: 'a shared ianaName would reintroduce the ambiguity this '
              'replaces');
    });

    test('the three entries with stale data carry no ianaName', () {
      // Kwajalein is UTC+12 since 1993, Brazil dropped DST in 2019, and Guyana
      // is UTC-4 — so no IANA name means what these labels say. They keep
      // writing POSIX until the data is settled.
      final unnamed = kTimeZoneDefinitions
          .where((tz) => tz.ianaName == null)
          .map((tz) => tz.timeZoneID)
          .toSet();
      expect(unnamed, {'MHT12-NO-DST', 'BRT3', 'ART3-NO-DST'});
    });

    test('a named entry agrees with its own DST flag', () {
      // A DST-observing entry must not point at a zone with no DST rule, or the
      // indicator would contradict the firmware.
      for (final tz in kTimeZoneDefinitions.where((t) => t.ianaName != null)) {
        expect(matchByZoneName(tz.ianaName!)?.observesDST, tz.observesDST,
            reason: '${tz.timeZoneID} round-trips to a different DST flag');
      }
    });
  });

  group('resolveTimezone', () {
    test('prefers the zone name when the device sent one', () {
      final tz = resolveTimezone(
        zoneName: 'Asia/Singapore',
        localTimeZone: 'CST-8',
      );
      expect(tz?.timeZoneID, 'SGT-8-NO-DST');
    });

    test('falls back to POSIX when the zone name is empty', () {
      // What a router written by 2.7.1 or earlier looks like: the POSIX string
      // is set and `X_LINKSYS_LocalTimeZoneName` is empty (#1609 AC8).
      final tz = resolveTimezone(zoneName: '', localTimeZone: 'UTC-8');
      expect(tz?.timeZoneID, 'HKT-8-NO-DST');
    });

    test('falls back to POSIX when the zone name is not one of ours', () {
      final tz = resolveTimezone(
        zoneName: 'Europe/Dublin',
        localTimeZone: 'PST8PDT,M3.2.0/02:00,M11.1.0/02:00',
      );
      expect(tz?.timeZoneID, 'PST8');
    });

    test('is null when neither resolves', () {
      expect(resolveTimezone(zoneName: '', localTimeZone: 'UTC'), isNull);
      expect(resolveTimezone(zoneName: 'Europe/Dublin', localTimeZone: 'CST-8'),
          isNull);
    });

    // The firmware clears the name whenever the POSIX leaf is written, which is
    // what keeps the two consistent — but that is the firmware's promise, not
    // ours, and something else (the device's own zone list, a CLI, a cloud push)
    // could leave a name behind that the clock contradicts.
    test('a name the reported offset contradicts is not believed', () {
      final tz = resolveTimezone(
        zoneName: 'Asia/Taipei', // GMT+8
        localTimeZone: 'UTC-9', // JST, and what the device is really on
        reportedOffsetMinutes: 540,
      );
      expect(tz?.timeZoneID, 'JST-9-NO-DST',
          reason: 'the POSIX string agrees with the clock; the name does not');
    });

    test('a DST-observing name is believed at its DST offset', () {
      // New York in September: standard -300, reported -240.
      final tz = resolveTimezone(
        zoneName: 'America/New_York',
        localTimeZone: 'EST5EDT,M3.2.0,M11.1.0',
        reportedOffsetMinutes: -240,
      );
      expect(tz?.timeZoneID, 'EST5');
    });

    test('a non-DST name is not believed an hour off', () {
      final tz = resolveTimezone(
        zoneName: 'Asia/Singapore', // no DST, so +540 cannot be right
        localTimeZone: 'JST-9',
        reportedOffsetMinutes: 540,
      );
      expect(tz?.timeZoneID, isNot('SGT-8-NO-DST'));
    });

    test('with no clock reading the name is taken at face value', () {
      final tz = resolveTimezone(
        zoneName: 'Asia/Singapore',
        localTimeZone: 'UTC-9',
        reportedOffsetMinutes: null,
      );
      expect(tz?.timeZoneID, 'SGT-8-NO-DST');
    });
  });

  // Not the same question as `TimeZoneInfo.observesDST`, and conflating them was
  // a live regression: four legacy values are owned by exactly one entry and that
  // entry observes DST, so reading `observesDST` told the user daylight savings
  // was on for a router sitting on a fixed offset.
  group('dstInEffect', () {
    test('a name carries its own DST rule', () {
      expect(
          dstInEffect(
              zoneName: 'America/New_York',
              localTimeZone: 'EST5EDT,M3.2.0,M11.1.0'),
          isTrue);
      expect(dstInEffect(zoneName: 'Asia/Singapore', localTimeZone: '<+08>-8'),
          isFalse);
    });

    test('the four legacy values whose only owner observes DST read Off', () {
      // `UTC8`/`UTC9`/`UTC1`/`UTC3:30` have no non-DST sibling, so they resolve
      // to `PST8`/`AKST9`/`AZOT1`/`NST03:30`. The strings themselves carry no
      // transitions, so the device is not observing DST.
      for (final legacy in ['UTC8', 'UTC9', 'UTC1', 'UTC3:30']) {
        final resolved = matchTimezone(legacy);
        expect(resolved?.observesDST, isTrue,
            reason:
                '$legacy must still resolve to a DST-capable entry, or this '
                'test is no longer measuring the trap');
        expect(dstInEffect(zoneName: '', localTimeZone: legacy), isFalse,
            reason: '$legacy has no DST transitions in it');
      }
    });

    test('a legacy posixWithDST string reads On', () {
      expect(
          dstInEffect(
              zoneName: '',
              localTimeZone: 'PST8PDT,M3.2.0/02:00,M11.1.0/02:00'),
          isTrue);
    });

    test('an unresolvable string reads Off rather than throwing', () {
      expect(dstInEffect(zoneName: '', localTimeZone: 'UTC'), isFalse);
      expect(dstInEffect(zoneName: '', localTimeZone: ''), isFalse);
    });

    // The veto has to be applied here as well as in `resolveTimezone`, or the two
    // disagree: the label comes from the POSIX string because the clock
    // contradicts the name, while the DST state still comes off the name. The
    // card would then show Hong Kong with daylight savings on.
    test('a vetoed name does not get to decide the DST state', () {
      const args = (
        zoneName: 'America/New_York', // observes DST, standard -300
        localTimeZone: 'UTC-8', // GMT+8, no DST, and what the clock agrees with
        reported: 480,
      );
      expect(
          resolveTimezone(
            zoneName: args.zoneName,
            localTimeZone: args.localTimeZone,
            reportedOffsetMinutes: args.reported,
          )?.timeZoneID,
          'HKT-8-NO-DST');
      expect(
          dstInEffect(
            zoneName: args.zoneName,
            localTimeZone: args.localTimeZone,
            reportedOffsetMinutes: args.reported,
          ),
          isFalse,
          reason: 'the label resolved to Hong Kong, so the DST row must not be '
              'answering for New York');
    });
  });

  // linksys/FWDEV#198. The device names its own current zone; our resolution is
  // the fallback for when it cannot.
  group('resolveCurrentTimezone', () {
    const zones = kTimeZoneDefinitions;

    TimeSettingsUIModel settings({
      String? timeZoneId,
      bool? autoAdjustForDst,
      String zoneName = '',
      required String localTimeZone,
    }) =>
        TimeSettingsUIModel(
          enable: true,
          status: 'Synchronized',
          currentLocalTime: '',
          localTimeZone: localTimeZone,
          localTimeZoneName: zoneName,
          timeZoneId: timeZoneId,
          autoAdjustForDst: autoAdjustForDst,
          ntpServer1: '',
          ntpServer2: '',
          isSynchronized: true,
        );

    test('the device zone ID wins, and so does its DST state', () {
      // The zone name points elsewhere, as one left behind by #1609 would.
      final current = resolveCurrentTimezone(
        settings(
          timeZoneId: 'MST7-NO-DST',
          autoAdjustForDst: false,
          zoneName: 'America/Denver',
          localTimeZone: 'MST7',
        ),
        zones: zones,
      );

      expect(current.zone?.timeZoneID, 'MST7-NO-DST');
      expect(current.dstOn, isFalse);
    });

    test('a DST zone ID reports the device DST state', () {
      final current = resolveCurrentTimezone(
        settings(
          timeZoneId: 'CET-1',
          autoAdjustForDst: true,
          localTimeZone: 'CET-1CEST,M3.5.0/02:00,M10.5.0/03:00',
        ),
        zones: zones,
      );

      expect(current.zone?.timeZoneID, 'CET-1');
      expect(current.dstOn, isTrue);
    });

    test('an empty zone ID falls back, DST state included', () {
      // What a zone #1609 saved by IANA name reads back: the device cannot match
      // its POSIX string, so the ID is '' and DST reads false even under DST.
      final current = resolveCurrentTimezone(
        settings(
          timeZoneId: '',
          autoAdjustForDst: false,
          zoneName: 'Pacific/Auckland',
          localTimeZone: 'NZST-12NZDT,M9.5.0,M4.1.0/3',
        ),
        zones: zones,
      );

      expect(current.zone?.timeZoneID, 'NZST-12');
      expect(current.dstOn, isTrue,
          reason:
              'the device reads false for an unmatched zone even under DST');
    });

    test('a firmware without the leaves falls back', () {
      final current = resolveCurrentTimezone(
        settings(localTimeZone: 'PST8PDT,M3.2.0/02:00,M11.1.0/02:00'),
        zones: zones,
      );

      expect(current.zone?.timeZoneID, 'PST8');
      expect(current.dstOn, isTrue);
    });

    test('a zone ID not in the list falls back rather than going blank', () {
      final current = resolveCurrentTimezone(
        settings(
          timeZoneId: 'NOT-A-ZONE',
          autoAdjustForDst: true,
          zoneName: 'Asia/Tokyo',
          localTimeZone: 'JST-9',
        ),
        zones: zones,
      );

      expect(current.zone?.timeZoneID, 'JST-9-NO-DST');
      expect(current.dstOn, isFalse);
    });

    test('a fallback zone is returned as the row from the list given', () {
      // The cards and the dialog resolve against the device catalogue, so a
      // fallback must hand back *that* row — with the device's own label — not
      // the built-in entry it was matched through.
      const deviceRow = TimeZoneInfo(
        timeZoneID: 'JST-9-NO-DST',
        utcOffsetMinutes: 540,
        observesDST: false,
        description: '(GMT+09:00) Japan, Korea (device label)',
      );

      final current = resolveCurrentTimezone(
        settings(
          timeZoneId: '',
          zoneName: 'Asia/Tokyo',
          localTimeZone: 'JST-9',
        ),
        zones: const [deviceRow],
      );

      expect(
          current.zone?.description, '(GMT+09:00) Japan, Korea (device label)');
    });

    test('nothing resolvable is null with DST off', () {
      final current = resolveCurrentTimezone(
        settings(timeZoneId: '', autoAdjustForDst: false, localTimeZone: 'UTC'),
        zones: zones,
      );

      expect(current.zone, isNull);
      expect(current.dstOn, isFalse);
    });
  });
}
