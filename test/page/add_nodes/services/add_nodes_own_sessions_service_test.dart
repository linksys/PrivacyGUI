// How the tab keeps the sessions it started, and asks its other tabs about
// them (linksys/PrivacyGUI#2072).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_own_session.dart';
import 'package:privacy_gui/page/add_nodes/services/add_nodes_own_sessions_service.dart';

import '../../../mocks/provider_overrides/mock_add_nodes.dart';

final _at = DateTime.utc(2026, 12, 11, 9);

AddNodesOwnSession _own(int session, {bool stopped = false}) =>
    AddNodesOwnSession(
        session: session, isScan: false, stopped: stopped, recordedAt: _at);

void main() {
  late MemoryAddNodesOwnSessionsStore store;
  late FakeAddNodesTabChannel channel;
  late AddNodesOwnSessionsService service;

  setUp(() {
    store = MemoryAddNodesOwnSessionsStore();
    channel = FakeAddNodesTabChannel();
    service = AddNodesOwnSessionsService(store, channel);
  });

  group('keeping', () {
    test('a tab that kept nothing holds no sessions', () {
      expect(service.load(), isEmpty);
    });

    test('what is saved loads back, in order', () {
      service.save([_own(900), _own(901, stopped: true)]);

      expect(service.load(), [_own(900), _own(901, stopped: true)]);
    });

    test('saving none clears the tab, rather than keeping an empty list', () {
      service.save([_own(900)]);
      service.save(const []);

      expect(store.value, isNull);
    });
  });

  group('what does not read is forgotten, not thrown', () {
    for (final raw in ['not json', '{"session": 900}', '900', '"text"']) {
      test(raw, () {
        store.value = raw;
        expect(service.load(), isEmpty);
      });
    }

    test('an entry that does not read leaves the others', () {
      store.value = jsonEncode([
        {'session': 899},
        _own(900).toJson(),
      ]);

      expect(service.load(), [_own(900)]);
    });
  });

  group("the app's other tabs", () {
    test('are asked whether one follows a session', () async {
      channel.followedElsewhere.add(900);

      expect(await service.anotherTabFollows(900), isTrue);
      expect(await service.anotherTabFollows(901), isFalse);
    });

    test('are answered for a session until told to stop', () {
      final stop = service.answerWhileFollowing(900);
      expect(channel.answering, [900]);

      stop();
      expect(channel.answering, isEmpty);
    });
  });
}
