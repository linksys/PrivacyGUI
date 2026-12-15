import 'notifier_scanner.dart';
import 'source_scan.dart';

/// Holds `lib/` to `constitution.md` 4.1: no `StateNotifier`, and a
/// `ChangeNotifier` only for a `Listenable` that a framework API takes.
void main() {
  testNoFindings(
    section: '4.1',
    scope: 'lib/',
    scan: () => findStateManagementViolations(dartSources('lib')),
    fix: 'Hold the state in a Notifier, or an AsyncNotifier when it loads '
        'asynchronously.',
  );
}
