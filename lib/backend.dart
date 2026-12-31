import 'package:privacy_gui/core/data/data_backend.dart';
import 'package:privacy_gui/core/usp/providers/usp_data_backend.dart';

/// Which backend the app runs on. This is the composition root: the one file
/// outside the connection layer (the services, `lib/core/usp/` and
/// `lib/generated/`) that names it. Replacing the backend replaces those
/// three and this file (#2220).
///
/// Call it once, before any provider is read. `main()` does, and so does
/// `test/flutter_test_config.dart` for the tests.
void installBackend() => installDataBackend(const UspDataBackend());
