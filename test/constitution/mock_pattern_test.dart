import 'mock_scanner.dart';
import 'source_scan.dart';

/// Holds `test/` to `constitution.md` 3.6: mocks are generated from a spec
/// in `test/mocks/mockito_specs/` that uses `@GenerateNiceMocks`, no mock is
/// written by hand, and a class named `Mock[ClassName]` implements
/// `ClassName`.
void main() {
  testNoFindings(
    section: '3.6',
    scope: 'test/',
    scan: () => findMockViolations(dartSources('test')),
    fix: 'Generate the mock from a spec in test/mocks/mockito_specs/, or name '
        'a stub so that it does not start with Mock.',
  );
}
