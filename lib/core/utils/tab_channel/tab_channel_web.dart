import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math';

import 'package:privacy_gui/core/utils/logger.dart';
import 'package:web/web.dart' as web;

/// This tab, for the length of its page: a reload starts a new one. Every
/// message carries it, because a `BroadcastChannel` also delivers to the other
/// channel objects of the same tab, and a tab must not answer itself.
final String _thisTab =
    List.generate(4, (_) => Random().nextInt(0x7fffffff).toRadixString(16))
        .join();

const _ask = 'ask';
const _held = 'held';

String _message(String type, String key, String id) =>
    jsonEncode({'type': type, 'key': key, 'id': id, 'tab': _thisTab});

/// The message [event] carries, or null when it is not one of these, or is
/// this tab's own.
Map<String, Object?>? _read(web.MessageEvent event) {
  final data = event.data.dartify();
  if (data is! String) return null;
  try {
    final message = jsonDecode(data);
    if (message is! Map<String, Object?>) return null;
    if (message['tab'] == _thisTab) return null;
    return message;
  } on FormatException {
    return null;
  }
}

/// Asks the app's other open tabs, over [channel], whether one of them holds
/// [key], and completes true once one answers within [wait].
///
/// What a tab cannot tell from its own storage: a tab the browser duplicated
/// starts with a copy of `sessionStorage`, so both tabs read the same entries
/// as their own, while a reloaded tab is the only one left that reads them.
///
/// Never throws. A browser without `BroadcastChannel`, or one that refuses
/// it, has nobody to answer, so this completes false.
Future<bool> askOtherTabs(
  String channel,
  String key, {
  Duration wait = const Duration(milliseconds: 300),
}) async {
  final web.BroadcastChannel port;
  try {
    port = web.BroadcastChannel(channel);
  } catch (e) {
    logger.w('[TabChannel]: no channel $channel: $e');
    return false;
  }
  final id = Random().nextInt(0x7fffffff).toRadixString(16);
  final answered = Completer<bool>();
  port.onmessage = ((web.MessageEvent event) {
    final message = _read(event);
    if (message == null) return;
    if (message['type'] == _held && message['id'] == id) {
      if (!answered.isCompleted) answered.complete(true);
    }
  }).toJS;
  final timer = Timer(wait, () {
    if (!answered.isCompleted) answered.complete(false);
  });
  try {
    port.postMessage(_message(_ask, key, id).toJS);
    return await answered.future;
  } catch (e) {
    logger.w('[TabChannel]: asking over $channel failed: $e');
    return false;
  } finally {
    timer.cancel();
    port.close();
  }
}

/// Answers [askOtherTabs] for [key] over [channel] from this tab until the
/// returned function is called.
///
/// Never throws: a browser without `BroadcastChannel` answers nothing.
void Function() answerOtherTabs(String channel, String key) {
  final web.BroadcastChannel port;
  try {
    port = web.BroadcastChannel(channel);
  } catch (e) {
    logger.w('[TabChannel]: no channel $channel: $e');
    return () {};
  }
  port.onmessage = ((web.MessageEvent event) {
    final message = _read(event);
    if (message == null) return;
    if (message['type'] != _ask || message['key'] != key) return;
    final id = message['id'];
    if (id is! String) return;
    try {
      port.postMessage(_message(_held, key, id).toJS);
    } catch (e) {
      logger.w('[TabChannel]: answering over $channel failed: $e');
    }
  }).toJS;
  var closed = false;
  return () {
    if (closed) return;
    closed = true;
    port.close();
  };
}
