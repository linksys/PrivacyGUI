import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/core/utils/tab_storage/tab_storage.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_own_session.dart';

/// Where the sessions this tab started are kept across a reload.
///
/// A provider so a test can keep them in memory and read back what was
/// written.
abstract class AddNodesOwnSessionsStore {
  String? read();
  void write(String? value);
}

/// The tab's `sessionStorage`: kept across a reload, and per tab, so another
/// tab or device still reads this tab's sessions as someone else's.
class TabAddNodesOwnSessionsStore implements AddNodesOwnSessionsStore {
  const TabAddNodesOwnSessionsStore();

  static const _key = 'add_nodes_own_sessions';

  @override
  String? read() => readTabStorage(_key);

  @override
  void write(String? value) => writeTabStorage(_key, value);
}

final addNodesOwnSessionsStoreProvider = Provider<AddNodesOwnSessionsStore>(
    (ref) => const TabAddNodesOwnSessionsStore());

/// The add-nodes sessions this tab started (#2072), newest last.
///
/// Not autoDispose: the page that started a session is gone by the time it
/// matters, which is when the page opens again — after a `Stop()` that is
/// still winding down, or after a reload.
final addNodesOwnSessionsProvider =
    NotifierProvider<AddNodesOwnSessionsNotifier, List<AddNodesOwnSession>>(
  AddNodesOwnSessionsNotifier.new,
);

class AddNodesOwnSessionsNotifier extends Notifier<List<AddNodesOwnSession>> {
  static const _tag = '[AddNodes]';

  /// How many sessions are kept. One is all the page ever asks about — the
  /// router runs one session at a time — so this only bounds what is written.
  static const kept = 8;

  /// How long a session is remembered. The firmware treats a session older
  /// than an hour as wedged and lets a new request replace it
  /// (`SESSION_MAX_AGE` in ble-onboard-pair), so no session of this tab's runs
  /// longer. Forgetting it then also keeps a counter from naming a later
  /// session: the counter is the router's uptime in seconds, so it starts again
  /// after a reboot.
  static const maxAge = Duration(hours: 1);

  late AddNodesOwnSessionsStore _store;

  @override
  List<AddNodesOwnSession> build() {
    _store = ref.watch(addNodesOwnSessionsStoreProvider);
    return _fresh(_load());
  }

  /// This tab's session with the router's counter [session], or null when it
  /// is someone else's — or this tab's from too long ago to be sure.
  AddNodesOwnSession? find(int session) {
    for (final own in _fresh(state).reversed) {
      if (own.session == session) return own;
    }
    return null;
  }

  /// Remembers [own], in place of any session with the same counter.
  void remember(AddNodesOwnSession own) {
    final next = [
      for (final s in _fresh(state))
        if (s.session != own.session) s,
      own,
    ];
    _save(next.length > kept ? next.sublist(next.length - kept) : next);
  }

  /// Notes that this tab sent a `Stop()` for [session], or, with [stopped]
  /// false, takes the note back because the `Stop()` failed.
  void markStopped(int session, {bool stopped = true}) {
    if (find(session) == null) return;
    _save([
      for (final s in _fresh(state))
        s.session == session ? s.copyWith(stopped: stopped) : s,
    ]);
  }

  List<AddNodesOwnSession> _fresh(List<AddNodesOwnSession> sessions) {
    final now = clock.now();
    return [
      for (final s in sessions)
        if (now.difference(s.recordedAt) < maxAge) s,
    ];
  }

  List<AddNodesOwnSession> _load() {
    final raw = _store.read();
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final json in decoded) AddNodesOwnSession.fromJson(json),
      ].whereType<AddNodesOwnSession>().toList();
    } on FormatException catch (e) {
      logger.w('$_tag the remembered sessions do not read; forgetting them',
          error: e);
      return const [];
    }
  }

  void _save(List<AddNodesOwnSession> sessions) {
    state = sessions;
    _store.write(sessions.isEmpty
        ? null
        : jsonEncode([for (final s in sessions) s.toJson()]));
  }
}
