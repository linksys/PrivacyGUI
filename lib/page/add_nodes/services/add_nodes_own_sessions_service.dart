import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/core/utils/tab_channel/tab_channel.dart';
import 'package:privacy_gui/core/utils/tab_storage/tab_storage.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_own_session.dart';

/// Where the sessions this tab started are kept across a reload (#2072).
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

/// Whether another open tab of the app is following a session (#2072).
///
/// The tab's storage cannot tell: a tab the browser duplicates starts with a
/// copy of `sessionStorage`, so it reads the sessions of the tab it was copied
/// from as its own, as a reloaded tab does. Only the original tab can say it
/// is still there, so a tab following a session answers for it, and a tab
/// about to follow one asks first. A reloaded tab's page is gone, and nobody
/// answers.
///
/// A provider so a test can say which sessions another tab follows.
abstract class AddNodesTabChannel {
  /// Whether another tab answers that it follows [session].
  Future<bool> anotherTabFollows(int session);

  /// Answers [anotherTabFollows] for [session] from this tab until the
  /// returned function is called.
  void Function() answerWhileFollowing(int session);
}

/// The browser's `BroadcastChannel`, through `tab_channel`.
class BroadcastAddNodesTabChannel implements AddNodesTabChannel {
  const BroadcastAddNodesTabChannel();

  static const _channel = 'privacy_gui.add_nodes.sessions';

  @override
  Future<bool> anotherTabFollows(int session) =>
      askOtherTabs(_channel, '$session');

  @override
  void Function() answerWhileFollowing(int session) =>
      answerOtherTabs(_channel, '$session');
}

final addNodesTabChannelProvider =
    Provider<AddNodesTabChannel>((ref) => const BroadcastAddNodesTabChannel());

/// Reads and writes the sessions this tab started, and asks the app's other
/// tabs about them (#2072).
///
/// Never throws: what the tab keeps is a convenience, so storage that does not
/// read is storage that holds nothing.
class AddNodesOwnSessionsService {
  AddNodesOwnSessionsService(this._store, this._channel);

  static const _tag = '[AddNodes]';

  final AddNodesOwnSessionsStore _store;
  final AddNodesTabChannel _channel;

  /// The sessions the tab holds, oldest first. One that does not read — from
  /// an older build, or edited by hand — is left out.
  List<AddNodesOwnSession> load() {
    final raw = _store.read();
    if (raw == null) return const [];
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      logger.w('$_tag the remembered sessions do not read; forgetting them',
          error: e);
      return const [];
    }
    if (decoded is! List) return const [];
    return [
      for (final json in decoded) AddNodesOwnSession.fromJson(json),
    ].whereType<AddNodesOwnSession>().toList();
  }

  /// Replaces what the tab holds with [sessions]; none clears it.
  void save(List<AddNodesOwnSession> sessions) => _store.write(sessions.isEmpty
      ? null
      : jsonEncode([for (final s in sessions) s.toJson()]));

  /// Whether another open tab of the app follows [session].
  Future<bool> anotherTabFollows(int session) =>
      _channel.anotherTabFollows(session);

  /// Answers [anotherTabFollows] for [session] until the returned function is
  /// called.
  void Function() answerWhileFollowing(int session) =>
      _channel.answerWhileFollowing(session);
}

final addNodesOwnSessionsServiceProvider =
    Provider<AddNodesOwnSessionsService>((ref) => AddNodesOwnSessionsService(
          ref.watch(addNodesOwnSessionsStoreProvider),
          ref.watch(addNodesTabChannelProvider),
        ));
