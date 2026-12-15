import 'notifier_scanner.dart';
import 'source_scan.dart';

/// Holds `lib/` to `constitution.md` 4.2: a `…State` class that a notifier
/// holds extends `Equatable` and lists every field in `props`.
void main() {
  testNoFindings(
    section: '4.2',
    scope: 'lib/',
    scan: () => findStateEqualityViolations(dartSources('lib')),
    fix: 'Extend Equatable, and list every field in props.',
  );
}
