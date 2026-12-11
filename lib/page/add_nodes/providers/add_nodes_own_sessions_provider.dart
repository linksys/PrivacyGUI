import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_own_session.dart';
import 'package:privacy_gui/page/add_nodes/services/add_nodes_own_sessions_service.dart';

/// The add-nodes sessions this tab started (#2072), newest last.
///
/// Not autoDispose: the page that started a session is gone by the time it
/// matters, which is when the page opens again — after a `Stop()` that is
/// still winding down, or after a reload. What the tab keeps, and how, is
/// [AddNodesOwnSessionsService]'s.
final addNodesOwnSessionsProvider =
    NotifierProvider<AddNodesOwnSessionsNotifier, List<AddNodesOwnSession>>(
  AddNodesOwnSessionsNotifier.new,
);

class AddNodesOwnSessionsNotifier extends Notifier<List<AddNodesOwnSession>> {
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

  late AddNodesOwnSessionsService _service;

  @override
  List<AddNodesOwnSession> build() {
    _service = ref.watch(addNodesOwnSessionsServiceProvider);
    return _fresh(_service.load());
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
    final sessions = _fresh(state);
    if (!sessions.any((s) => s.session == session)) return;
    _save([
      for (final s in sessions)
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

  void _save(List<AddNodesOwnSession> sessions) {
    state = sessions;
    _service.save(sessions);
  }
}
