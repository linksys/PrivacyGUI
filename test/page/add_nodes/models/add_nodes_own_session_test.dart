// What a tab keeps of a session it started (linksys/PrivacyGUI#2072): written
// to the tab's sessionStorage and read back after a reload, so a read must
// survive the round trip and refuse anything that is not one.

import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_own_session.dart';

final _at = DateTime.utc(2026, 12, 10, 9, 30);

void main() {
  group('round trip', () {
    test('a Start(MACAddresses) keeps its nodes', () {
      final own = AddNodesOwnSession(
        session: 900,
        isScan: false,
        targets: const {'AA:BB:CC:00:00:11', 'AA:BB:CC:00:00:13'},
        stopped: true,
        recordedAt: _at,
      );

      expect(AddNodesOwnSession.fromJson(own.toJson()), own);
    });

    test('a Start() or a Scan() keeps no nodes, not an empty list', () {
      for (final isScan in [false, true]) {
        final own =
            AddNodesOwnSession(session: 900, isScan: isScan, recordedAt: _at);

        expect(own.toJson().containsKey('targets'), isFalse);
        final read = AddNodesOwnSession.fromJson(own.toJson())!;
        expect(read, own);
        expect(read.targets, isNull,
            reason: 'null names every row as the session\'s; an empty set '
                'would name none');
      }
    });

    test('the time is kept in UTC, and reads back as the same moment', () {
      final local = DateTime(2026, 12, 10, 17, 30);
      final own =
          AddNodesOwnSession(session: 900, isScan: false, recordedAt: local);

      final json = own.toJson();
      expect(json['at'], endsWith('Z'));
      expect(
          AddNodesOwnSession.fromJson(json)!.recordedAt.isAtSameMomentAs(local),
          isTrue);
    });
  });

  group('what is not a session reads as none', () {
    final good = AddNodesOwnSession(
      session: 900,
      isScan: false,
      targets: const {'AA:BB:CC:00:00:11'},
      recordedAt: _at,
    ).toJson();

    test('anything but a map', () {
      for (final json in [
        null,
        900,
        'session',
        <Object?>[good]
      ]) {
        expect(AddNodesOwnSession.fromJson(json), isNull, reason: '$json');
      }
    });

    for (final field in ['session', 'scan', 'stopped', 'at']) {
      test('a map without its $field', () {
        expect(AddNodesOwnSession.fromJson({...good}..remove(field)), isNull);
      });
    }

    for (final (field, value) in [
      ('session', '900'),
      ('scan', 'false'),
      ('stopped', 0),
      ('at', 1765359000),
      ('at', 'not a time'),
      ('targets', 'AA:BB:CC:00:00:11'),
      ('targets', [11]),
    ]) {
      test('$field written as ${value.runtimeType} $value', () {
        expect(AddNodesOwnSession.fromJson({...good, field: value}), isNull);
      });
    }
  });

  test('copyWith changes whether it was stopped, and nothing else', () {
    final own = AddNodesOwnSession(
      session: 900,
      isScan: true,
      targets: const {'AA:BB:CC:00:00:11'},
      recordedAt: _at,
    );

    final stopped = own.copyWith(stopped: true);
    expect(stopped.stopped, isTrue);
    expect(stopped.copyWith(stopped: false), own);
    expect(own.copyWith(), own);
  });
}
