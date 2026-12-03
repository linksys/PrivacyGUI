import 'notifier_scanner.dart';
import 'source_scan.dart';

/// Holds `lib/` to `constitution.md` 5.1 and 5.2 for notifiers: a file that
/// declares a notifier provider is `*_provider.dart`, a notifier class ends in
/// `Notifier`, and its provider ends in `Provider` with no `Notifier` in its
/// name.
void main() {
  testNoFindings(
    section: '5.1 and 5.2',
    scope: 'lib/',
    scan: () => findNotifierNamingViolations(dartSources('lib')),
    fix: 'Rename the file, the class or the provider.',
  );
}
