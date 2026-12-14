/// Storage that lives as long as one browser tab: the browser's
/// `sessionStorage`. It survives a reload of the tab, and no other tab or
/// device sees it.
///
/// This is the non-web stub, selected by conditional export when
/// `dart.library.js_interop` is unavailable (the Dart VM, tests, mobile): there
/// is no tab, so nothing is kept — a read finds nothing and a write is dropped.
String? readTabStorage(String key) => null;

/// Writes [value] under [key], or removes the key when [value] is null.
void writeTabStorage(String key, String? value) {}
