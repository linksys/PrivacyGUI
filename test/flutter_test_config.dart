import 'dart:async';

import 'package:privacy_gui/backend.dart';

/// Installs the app's backend before every test file, as `main()` does before
/// the app starts, so the `lib/core/data/` facades have their bodies (#2220).
///
/// `flutter_test_config.dart` is directory-scoped, and only the nearest one
/// runs: the configs under `test/golden_test/` and
/// `test/page/dhcp/views/components/` install the backend too.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  installBackend();
  await testMain();
}
