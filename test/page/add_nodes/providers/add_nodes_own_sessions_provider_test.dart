// The sessions a tab started, remembered beyond the page so that the page
// opened again can tell them from someone else's (linksys/PrivacyGUI#2072).

import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_own_session.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_own_sessions_provider.dart';
import 'package:privacy_gui/page/add_nodes/services/add_nodes_own_sessions_service.dart';

import '../../../mocks/provider_overrides/mock_add_nodes.dart';

final _now = DateTime.utc(2026, 12, 10, 9);

AddNodesOwnSession _own(
  int session, {
  bool isScan = false,
  Set<String>? targets,
  bool stopped = false,
  DateTime? at,
}) =>
    AddNodesOwnSession(
      session: session,
      isScan: isScan,
      targets: targets,
      stopped: stopped,
      recordedAt: at ?? _now,
    );

void main() {
  late MemoryAddNodesOwnSessionsStore store;

  setUp(() => store = MemoryAddNodesOwnSessionsStore());

  ProviderContainer containerOn(MemoryAddNodesOwnSessionsStore store) {
    final container = ProviderContainer(overrides: [
      addNodesOwnSessionsStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  AddNodesOwnSessionsNotifier memoryOf(ProviderContainer container) =>
      container.read(addNodesOwnSessionsProvider.notifier);

  /// Runs [body] with the clock at [at], `_now` by default.
  T at<T>(T Function() body, {DateTime? at}) =>
      withClock(Clock.fixed(at ?? _now), body);

  group('remembering', () {
    test('a session it remembers is found by its counter; any other is not',
        () {
      at(() {
        final memory = memoryOf(containerOn(store));
        memory.remember(_own(900, targets: {'AA:BB:CC:00:00:11'}));

        expect(memory.find(900), _own(900, targets: {'AA:BB:CC:00:00:11'}));
        expect(memory.find(901), isNull);
      });
    });

    test('a stop is noted on that session only', () {
      at(() {
        final memory = memoryOf(containerOn(store));
        memory.remember(_own(900));
        memory.remember(_own(901));

        memory.markStopped(901);

        expect(memory.find(900)!.stopped, isFalse);
        expect(memory.find(901)!.stopped, isTrue);
      });
    });

    test('a stop for a session it never started is ignored', () {
      at(() {
        final memory = memoryOf(containerOn(store));

        memory.markStopped(900);

        expect(memory.find(900), isNull);
        expect(store.value, isNull, reason: 'nothing written');
      });
    });

    test('the same counter remembered again replaces the first', () {
      at(() {
        final memory = memoryOf(containerOn(store));
        memory.remember(_own(900, stopped: true));
        memory.remember(_own(900));

        expect(memory.find(900)!.stopped, isFalse);
        expect(jsonDecode(store.value!), hasLength(1));
      });
    });

    test('only the latest few are kept', () {
      at(() {
        final memory = memoryOf(containerOn(store));
        for (var i = 0; i < AddNodesOwnSessionsNotifier.kept + 3; i++) {
          memory.remember(_own(900 + i));
        }

        expect(jsonDecode(store.value!),
            hasLength(AddNodesOwnSessionsNotifier.kept));
        expect(memory.find(900), isNull, reason: 'the oldest went first');
        expect(
            memory.find(900 + AddNodesOwnSessionsNotifier.kept + 2), isNotNull);
      });
    });
  });

  group('across a reload', () {
    test('a new container on the same tab finds what the first remembered', () {
      at(() {
        final first = memoryOf(containerOn(store));
        first.remember(_own(900, targets: {'AA:BB:CC:00:00:11'}));
        first.remember(_own(2001, isScan: true));
        first.markStopped(2001);

        final second = memoryOf(containerOn(store));

        expect(second.find(900), _own(900, targets: {'AA:BB:CC:00:00:11'}));
        expect(second.find(2001), _own(2001, isScan: true, stopped: true));
      });
    });

    test('another tab, with storage of its own, finds none of them', () {
      at(() {
        memoryOf(containerOn(store)).remember(_own(900));

        final otherTab =
            memoryOf(containerOn(MemoryAddNodesOwnSessionsStore()));

        expect(otherTab.find(900), isNull);
      });
    });

    test('what does not read as sessions is forgotten, not thrown', () {
      for (final raw in [
        'not json',
        '{"session": 900}',
        '[{"session": "900", "scan": false, "stopped": false, "at": "x"}]',
      ]) {
        at(() {
          final memory =
              memoryOf(containerOn(MemoryAddNodesOwnSessionsStore(raw)));
          expect(memory.find(900), isNull, reason: raw);
        });
      }
    });

    test('one entry that does not read leaves the others', () {
      final good = _own(900).toJson();
      store.value = jsonEncode([
        {'session': 899},
        good,
      ]);

      at(() => expect(memoryOf(containerOn(store)).find(900), _own(900)));
    });
  });

  group('forgetting', () {
    test("a session older than the firmware's own hour is not this tab's", () {
      at(() => memoryOf(containerOn(store)).remember(_own(900)));

      final later = _now.add(AddNodesOwnSessionsNotifier.maxAge);
      at(() => expect(memoryOf(containerOn(store)).find(900), isNull),
          at: later);
      at(() => expect(memoryOf(containerOn(store)).find(900), isNotNull),
          at: later.subtract(const Duration(minutes: 1)));
    });
  });
}
