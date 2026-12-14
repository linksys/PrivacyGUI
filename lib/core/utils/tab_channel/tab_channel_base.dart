/// Asks the app's other open tabs, over [channel], whether one of them holds
/// [key], and completes true once one answers within [wait].
///
/// What a tab cannot tell from its own storage: a tab the browser duplicated
/// starts with a copy of `sessionStorage`, so both tabs read the same entries
/// as their own, while a reloaded tab is the only one left that reads them.
///
/// This is the non-web stub, selected by conditional export when
/// `dart.library.js_interop` is unavailable (the Dart VM, tests, mobile): there
/// are no other tabs, so nobody answers.
Future<bool> askOtherTabs(
  String channel,
  String key, {
  Duration wait = const Duration(milliseconds: 300),
}) async =>
    false;

/// Answers [askOtherTabs] for [key] over [channel] from this tab until the
/// returned function is called.
///
/// The non-web stub: there are no other tabs to answer.
void Function() answerOtherTabs(String channel, String key) => () {};
