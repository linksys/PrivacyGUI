import 'notifier_scanner.dart';
import 'page_scanner.dart';
import 'source_scan.dart';

/// Holds `lib/` to `constitution.md` 5.1 and 5.2:
/// - a page, any widget `lib/route/` builds as a screen, is `*_view.dart`;
/// - a file that declares a notifier provider is `*_provider.dart`, a
///   notifier class ends in `Notifier`, and its provider ends in `Provider`
///   with no `Notifier` in its name.
void main() {
  testNoFindings(
    section: '5.1 for pages',
    scope: 'lib/',
    scan: () => findPageNamingViolations(dartSources('lib')),
    fix: 'Rename the file to *_view.dart.',
  );

  testNoFindings(
    section: '5.1 and 5.2 for notifiers',
    scope: 'lib/',
    scan: () => findNotifierNamingViolations(dartSources('lib')),
    fix: 'Rename the file, the class or the provider.',
  );
}
