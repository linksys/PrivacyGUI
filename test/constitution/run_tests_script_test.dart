import 'dart:io';

import 'package:test/test.dart';

/// Constitution 3.1 and 3.5 rely on `run_tests.sh` leaving out the golden and
/// loc tests, which have no golden images to compare against in this repo.
///
/// It also leaves out `layout-gate`, the layout gate's tests, which take long
/// enough to run in CI jobs of their own (#1802 P3, Decision 11).
void main() {
  // The commands, without the comments, which may quote other commands.
  final script = File('run_tests.sh')
      .readAsLinesSync()
      .where((line) => !line.trimLeft().startsWith('#'))
      .join('\n');
  final excludes = RegExp(r'--exclude-tags=\S+').allMatches(script).toList();

  /// The tags run_tests.sh excludes, as bash expands its argument.
  Set<String> excludedTags() {
    final result = Process.runSync(
      'bash',
      ['-c', 'printf %s ${excludes.single.group(0)}'],
      environment: const {},
      includeParentEnvironment: false,
    );
    final value = (result.stdout as String).replaceFirst('--exclude-tags=', '');
    return value.split('||').toSet();
  }

  test('run_tests.sh passes one --exclude-tags', () {
    // flutter test takes the option once: a second one replaces the first, and
    // the run would include golden and loc again.
    expect(excludes, hasLength(1));
  });

  test('run_tests.sh excludes the golden, loc and layout-gate tags', () {
    expect(excludedTags(), {'golden', 'loc', 'layout-gate'});
  });

  // `1.x / Unit Tests` leaves the tags out only as long as its legs go through
  // run_tests.sh, and each leg runs its own slice only as long as the slice
  // comes from the matrix (#2034).
  test('the legs of 1.x / Unit Tests run run_tests.sh, one slice each', () {
    final workflow = File('.github/workflows/ci-1x.yml').readAsStringSync();

    expect(workflow, contains('bash run_tests.sh reports'));
    expect(workflow, contains(r'TEST_TOTAL_SHARDS: ${{ strategy.job-total }}'));
    expect(workflow, contains(r'TEST_SHARD_INDEX: ${{ strategy.job-index }}'));
  });

  // `1.x / Unit Tests` runs the suite in legs (#2034), so the legs have to add
  // up to the whole suite: every test file in exactly one leg. run_tests.sh
  // runs here under /bin/sh, dash on CI, with a `flutter` that records its
  // arguments and a `dart` that passes.
  group('the legs', () {
    late Directory stubs;
    late File recorded;

    setUpAll(() {
      stubs = Directory.systemTemp.createTempSync('run_tests_legs');
      recorded = File('${stubs.path}/flutter_args');
      File('${stubs.path}/flutter').writeAsStringSync(
          '#!/bin/sh\nprintf "%s\\n" "\$@" > "${recorded.path}"\n');
      File('${stubs.path}/dart').writeAsStringSync('#!/bin/sh\nexit 0\n');
      Process.runSync(
          'chmod', ['+x', '${stubs.path}/flutter', '${stubs.path}/dart']);
    });

    tearDownAll(() => stubs.deleteSync(recursive: true));

    /// run_tests.sh's exit code and the arguments it gave `flutter`, or null
    /// when it did not run `flutter`.
    (int, List<String>?) runTests(Map<String, String> legs) {
      if (recorded.existsSync()) recorded.deleteSync();
      final result = Process.runSync(
        '/bin/sh',
        ['run_tests.sh', stubs.path],
        environment: {'PATH': '${stubs.path}:/usr/bin:/bin', ...legs},
        includeParentEnvironment: false,
      );
      return (
        result.exitCode,
        recorded.existsSync() ? recorded.readAsLinesSync() : null,
      );
    }

    List<String> testPaths(List<String> args) =>
        args.where((arg) => arg.endsWith('_test.dart')).toList();

    final testFiles = [
      for (final entity in Directory('test').listSync(recursive: true))
        if (entity is File && entity.path.endsWith('_test.dart')) entity.path,
    ];

    test('with no leg given, flutter test gets the command it always had', () {
      final (exitCode, args) = runTests({});

      expect(exitCode, 0);
      expect(args, [
        'test',
        '--file-reporter',
        'json:${stubs.path}/tests.json',
        '--exclude-tags=golden||loc||layout-gate',
      ]);
    });

    test('three legs run every test file once', () {
      final legs = [
        for (var index = 0; index < 3; index++)
          runTests({'TEST_TOTAL_SHARDS': '3', 'TEST_SHARD_INDEX': '$index'}),
      ];

      for (final (exitCode, args) in legs) {
        expect(exitCode, 0);
        expect(args!.take(4), [
          'test',
          '--file-reporter',
          'json:${stubs.path}/tests.json',
          '--exclude-tags=golden||loc||layout-gate'
        ]);
        expect(testPaths(args).length, closeTo(testFiles.length / 3, 1));
      }
      final paths = [for (final (_, args) in legs) ...testPaths(args!)];
      expect(paths.toSet(), hasLength(paths.length),
          reason: 'a file ran in two legs');
      expect(paths.toSet(), testFiles.toSet());
    });

    for (final (name, legs) in [
      ('only the total', {'TEST_TOTAL_SHARDS': '3'}),
      ('only the index', {'TEST_SHARD_INDEX': '0'}),
      (
        'an index past the last leg',
        {'TEST_TOTAL_SHARDS': '3', 'TEST_SHARD_INDEX': '3'}
      ),
      ('no legs', {'TEST_TOTAL_SHARDS': '0', 'TEST_SHARD_INDEX': '0'}),
      (
        'a total that is not a number',
        {'TEST_TOTAL_SHARDS': 'three', 'TEST_SHARD_INDEX': '0'}
      ),
      (
        'an index that is not a number',
        {'TEST_TOTAL_SHARDS': '3', 'TEST_SHARD_INDEX': '1,2'}
      ),
      // A leg with no files: given no path, flutter test would run them all.
      (
        'more legs than test files',
        {'TEST_TOTAL_SHARDS': '100000', 'TEST_SHARD_INDEX': '99999'}
      ),
    ]) {
      test('a leg given $name does not run', () {
        final (exitCode, args) = runTests(legs);

        expect(exitCode, 2);
        expect(args, isNull);
      });
    }
  });
}
