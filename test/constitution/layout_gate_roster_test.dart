import 'dart:io';

import 'package:test/test.dart';

import 'roster_scanner.dart';
import 'source_scan.dart';

/// Holds `lib/page` to `constitution.md` 3.3: every page has a case in #1802's
/// layout gate, a `testLocalizations` suite that constructs it, except for
/// the rows of the table in 3.3.
void main() {
  testAgainstTable(
    section: '3.3',
    table: 'layout-gate-roster',
    scope: 'lib/page',
    scan: () => findUncoveredPages(dartSources('lib'), dartSources('test')),
    fix: "Give the page a testLocalizations case that constructs it, in the "
        "feature's localizations/ directory (constitution 3.5).",
  );

  test('nothing in lib/ builds a page the roster calls unreachable', () {
    final built = builtUnreachablePages(
        File('constitution.md').readAsStringSync(), dartSources('lib'));

    expect(built, isEmpty,
        reason: 'These pages have a row that says "$unreachableReason", but '
            'lib/ builds them now:\n${bulletList(built)}\n'
            'Give each a testLocalizations case and delete its row '
            '(constitution 3.3).');
  });

  test(
      'nothing outside lib/route/ names the route of a page the roster calls '
      'unreachable', () {
    final navigated = navigatedUnreachablePages(
        File('constitution.md').readAsStringSync(), dartSources('lib'));

    expect(navigated, isEmpty,
        reason: 'These pages have a row that says "$unreachableRouteReason", '
            'but code outside lib/route/ names their route now:\n'
            '${bulletList(navigated)}\n'
            'Give each a testLocalizations case and delete its row '
            '(constitution 3.3).');
  });
}
