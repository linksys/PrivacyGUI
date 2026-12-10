import 'jnap_scanner.dart';
import 'source_scan.dart';

/// Holds `lib/` to `constitution.md` 2.1: only `RouterRepository` sends a
/// request to the router's JNAP endpoint.
void main() {
  testNoFindings(
    section: '2.1',
    scope: 'lib/',
    scan: () => findJnapRequestViolations(dartSources('lib')),
    fix: 'Send it through RouterRepository: send, transaction or '
        'scheduledCommand.',
  );
}
