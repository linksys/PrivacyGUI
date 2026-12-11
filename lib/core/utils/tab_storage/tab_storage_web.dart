import 'package:privacy_gui/core/utils/logger.dart';
import 'package:web/web.dart' as web;

/// Storage that lives as long as one browser tab: the browser's
/// `sessionStorage`. It survives a reload of the tab, and no other tab or
/// device sees it — except a tab the browser duplicated, which starts with a
/// copy.
///
/// Never throws. `sessionStorage` can refuse — a private window, storage
/// blocked for the site, a full quota — and what is kept here is a convenience,
/// so a refusal reads as nothing kept.
String? readTabStorage(String key) {
  try {
    return web.window.sessionStorage.getItem(key);
  } catch (e) {
    logger.w('[TabStorage]: reading $key failed: $e');
    return null;
  }
}

/// Writes [value] under [key], or removes the key when [value] is null.
void writeTabStorage(String key, String? value) {
  try {
    if (value == null) {
      web.window.sessionStorage.removeItem(key);
    } else {
      web.window.sessionStorage.setItem(key, value);
    }
  } catch (e) {
    logger.w('[TabStorage]: writing $key failed: $e');
  }
}
