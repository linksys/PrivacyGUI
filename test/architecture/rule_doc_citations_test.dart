// The rule docs cite the tree: constitution.md, CLAUDE.md, AGENTS.md and the
// constitution auditor name files, directories, classes and providers in
// backticks, and agents follow those names. Nothing failed when a cited name
// was renamed or deleted, so by November 2026 the constitution cited about 35
// that no longer existed, most of them in examples (#1832). This test is what
// keeps the citations true.
//
// A citation is a span in single backticks outside a fenced code block:
// - a path (it has a `/`): tracked by git, read from the repo root, or a
//   directory name alone (`models/`) anywhere. `[x]`, `<x>`, `*` and `**` are
//   wildcards, and `{a,b}` and `a|b` each alternative;
// - a file name (`usp_error.dart`): the one at the repo root, or the only
//   tracked file of that name;
// - a name (`UspClient`, `ref.watch()`, `[Feature]Notifier`): each part occurs
//   in Dart code, comments and strings removed, in the repo or a package it
//   resolves (.dart_tool/package_config.json), so `AsyncNotifier`, `Duration`
//   and `const` pass with no list.
// A span with a space, a hyphen, a digit first or a quote (a command, a flag,
// a version, `kebab-case`) cites nothing and is not read.
//
// Outside it, each a known gap rather than an oversight:
// - Each part of a dotted name is looked up on its own, against any name
//   anywhere. `UspDmzService.update` stays green after `update` is renamed, as
//   long as some other `update` exists.
// - An expression with a space or a call in the middle
//   (`ref.read(uspMutationLockProvider).withLock(...)`,
//   `localizeServiceError(context, error)`) is not read, and neither are the
//   arguments of a call that is (`ref.read(lanDataProvider.future)` checks
//   `ref` and `read` only).
//
// There is no allowlist. A span that is not a reference to this repo (a word
// such as UpperCamelCase, another repo, a path in the Flutter SDK) is written
// without backticks. Fenced code blocks are not read: an example in one is
// either copied from a file it names or replaced by a pointer to that file.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The docs whose citations are checked, from the repo root.
const _ruleDocs = [
  'constitution.md',
  'CLAUDE.md',
  'AGENTS.md',
  '.claude/agents/constitution-auditor.md',
];

/// What a citation can resolve against: the files git tracks and the names
/// that occur in Dart code.
class CitationIndex {
  CitationIndex({
    required this.paths,
    required this.names,
    this.packages = const {},
  });

  /// The packages the repo resolves, by name.
  final Set<String> packages;

  /// Tracked files, relative to the repo root, `/`-separated.
  final Set<String> paths;

  /// Every identifier that occurs in Dart code (comments and strings removed)
  /// in lib/, test/ and the resolved packages.
  final Set<String> names;

  /// How many tracked files have each file name.
  late final Map<String, int> basenameCounts = () {
    final counts = <String, int>{};
    for (final path in paths) {
      final name = path.substring(path.lastIndexOf('/') + 1);
      counts[name] = (counts[name] ?? 0) + 1;
    }
    return counts;
  }();

  /// Every directory that holds a tracked file, with a trailing `/`.
  late final Set<String> dirs = {
    for (final path in paths)
      for (var i = path.indexOf('/'); i != -1; i = path.indexOf('/', i + 1))
        path.substring(0, i + 1),
  };
}

/// A citation that does not resolve.
class CitationFailure {
  CitationFailure(this.doc, this.line, this.citation, this.reason);

  final String doc;
  final int line;
  final String citation;
  final String reason;

  @override
  String toString() => '$doc:$line: `$citation` — $reason';
}

/// The result of checking one doc.
class CitationReport {
  CitationReport(this.checked, this.failures);

  /// How many citations the doc has.
  final int checked;
  final List<CitationFailure> failures;
}

/// A span in single backticks.
final _codeSpan = RegExp(r'`([^`\n]+)`');

CitationReport checkCitations(String doc, String text, CitationIndex index) {
  var checked = 0;
  final failures = <CitationFailure>[];
  final lines = text.split('\n');
  var inFence = false;
  for (var i = 0; i < lines.length; i++) {
    // Code blocks are out of scope: an example in one is either copied from a
    // file it names or replaced by a pointer to that file.
    if (lines[i].trimLeft().startsWith('```')) {
      inFence = !inFence;
      continue;
    }
    if (inFence) continue;
    for (final match in _codeSpan.allMatches(lines[i])) {
      final citation = match.group(1)!.trim();
      switch (_resolve(citation, index)) {
        case _NotACitation():
          break;
        case _Resolves():
          checked++;
        case _Fails(:final reason):
          checked++;
          failures.add(CitationFailure(doc, i + 1, citation, reason));
      }
    }
  }
  return CitationReport(checked, failures);
}

/// What a resolver makes of a span.
sealed class _Verdict {
  const _Verdict();
}

/// The span is not a citation of the resolver's kind.
final class _NotACitation extends _Verdict {
  const _NotACitation();
}

/// The span cites something that exists.
final class _Resolves extends _Verdict {
  const _Resolves();
}

/// The span cites something that does not exist, for [reason].
final class _Fails extends _Verdict {
  const _Fails(this.reason);

  final String reason;

  /// This failure with [subject], the part of a citation that failed, in front.
  _Fails about(String subject) => _Fails('`$subject` $reason');
}

const _notACitation = _NotACitation();
const _resolves = _Resolves();

/// What [citation] is: the first resolver that reads it as its kind decides.
_Verdict _resolve(String citation, CitationIndex index) {
  // A space makes it a command or an expression, whatever else it holds.
  if (citation.contains(RegExp(r'\s'))) return _notACitation;
  for (final resolver in [_resolvePath, _resolveFileName, _resolveName]) {
    final verdict = resolver(citation, index);
    if (verdict is! _NotACitation) return verdict;
  }
  return _notACitation;
}

/// Whether [glob] holds a wildcard or a placeholder.
final _globChars = RegExp(r'[*\[<]');

/// Whether any of [candidates] matches [glob] whole.
bool _anyMatches(String glob, Iterable<String> candidates) {
  final pattern = RegExp('^${_globToRegExp(glob)}\$');
  return candidates.any(pattern.hasMatch);
}

/// A file name: a known extension, or a dotfile. It may hold a placeholder
/// (`[feature]_test_data.dart`) or a `*`.
final _fileName = RegExp(
  r'^([\w.\-\[\]<>*]*\.'
  r'(dart|md|sh|ya?ml|json|lock|m?ts|m?js|arb|html|wasm|py|txt|toml)'
  r'|\.[\w.-]+)$',
);

/// A type and a member (`AppSpacing.md`), which a file name cannot be: files
/// are snake_case (Article III).
final _typeMember = RegExp(r'^[A-Z][A-Za-z0-9]*[a-z][A-Za-z0-9]*\.\w+$');

/// Whether [citation], a file name with no directory, names the file of that
/// name at the repo root or the only tracked file of that name. One with a
/// placeholder resolves when it matches at least one tracked file name.
///
/// A dotfile that no tracked file is named after is not a file name: it is
/// read as a member (`.notifier`). So is a type's member that no file is named
/// after (`AppSpacing.md`).
_Verdict _resolveFileName(String citation, CitationIndex index) {
  if (!_fileName.hasMatch(citation)) return _notACitation;
  if (_globChars.hasMatch(citation)) {
    return _anyMatches(citation, index.basenameCounts.keys)
        ? _resolves
        : const _Fails('matches no tracked file name.');
  }
  if (index.paths.contains(citation)) return _resolves;
  final count = index.basenameCounts[citation] ?? 0;
  if (count == 1) return _resolves;
  if (count == 0) {
    if (citation.startsWith('.') || _typeMember.hasMatch(citation)) {
      return _notACitation;
    }
    return const _Fails('no tracked file has this name.');
  }
  return _Fails(
      'names $count tracked files and none at the root; write its path.');
}

/// A name as the docs write one: `Foo`, `foo.bar` or `.member`, with an
/// optional `@`, type arguments, an argument list and a trailing `:`. A part
/// may hold a placeholder (`[Feature]Notifier`, `{domain}`) or a `*`.
final _nameCitation = RegExp(
  r'^@?\.?('
  r'[A-Za-z_$\[{*][\w$\[\]{}*]*'
  r'(?:\.[A-Za-z_$\[{*][\w$\[\]{}*]*)*)'
  r'(?:<[^<>\s]*>)?(?:\([^()]*\))?:?$',
);

/// A placeholder in a name, or a `*`.
final _namePlaceholder = RegExp(r'\[[^\]]*\]|\{[^}]*\}|\*');

const _inCode = 'Dart code in lib/, test/ or a package';

/// Whether each part of [citation], a name, occurs in Dart code. Each part is
/// looked up on its own (see the header's known gaps).
_Verdict _resolveName(String citation, CitationIndex index) {
  final match = _nameCitation.firstMatch(citation);
  if (match == null) return _notACitation;
  final parts = match.group(1)!.split('.');
  // A tag such as `[USP]` is all placeholder: it names nothing.
  if (parts.every((p) => p.replaceAll(_namePlaceholder, '').isEmpty)) {
    return _notACitation;
  }
  for (final part in parts) {
    final _Verdict verdict;
    if (_namePlaceholder.hasMatch(part)) {
      final pattern = RegExp('^${part.splitMapJoin(
        _namePlaceholder,
        onMatch: (m) => m[0] == '*' ? r'[\w$]*' : r'[\w$]+',
        onNonMatch: RegExp.escape,
      )}\$');
      verdict = index.names.any(pattern.hasMatch)
          ? _resolves
          : const _Fails('matches no name in $_inCode.');
    } else if (parts.length == 1 && index.packages.contains(part)) {
      verdict = _resolves; // A package the repo depends on (`go_router`).
    } else {
      verdict = index.names.contains(part)
          ? _resolves
          : const _Fails('occurs in no $_inCode.');
    }
    if (verdict is _Fails) {
      return parts.length == 1 ? verdict : verdict.about(part);
    }
  }
  return _resolves;
}

/// Whether [citation], a repo path, resolves.
///
/// A path is read from the repo root (OpenSpec's `@/` and a leading `./` are
/// the root too), except a directory name alone (`models/`), which names one
/// anywhere. `{a,b}` and `a|b` stand for each alternative, and each must
/// resolve. `[x]`, `<x>` and `*` stand for any one path segment or part of
/// one, `**` for any number of segments, and a pattern resolves when it
/// matches at least one tracked path.
_Verdict _resolvePath(String citation, CitationIndex index) {
  if (!citation.contains('/')) return _notACitation;
  var path = citation;
  if (path.startsWith('@/')) path = path.substring(2);
  if (path.startsWith('./')) path = path.substring(2);
  for (final candidate in _expand(path)) {
    final verdict = _resolveOnePath(candidate, index);
    if (verdict is _Fails) {
      return candidate == path ? verdict : verdict.about(candidate);
    }
  }
  return _resolves;
}

/// [path] with each `{a,b}` and each `a|b` segment expanded.
List<String> _expand(String path) {
  final brace = RegExp(r'\{([^{}]*)\}').firstMatch(path);
  if (brace != null) {
    return [
      for (final alternative in brace.group(1)!.split(','))
        ..._expand(path.replaceRange(brace.start, brace.end, alternative)),
    ];
  }
  var paths = [''];
  final segments = path.split('/');
  for (var i = 0; i < segments.length; i++) {
    final separator = i == 0 ? '' : '/';
    paths = [
      for (final prefix in paths)
        for (final alternative in segments[i].split('|'))
          '$prefix$separator$alternative',
    ];
  }
  return paths;
}

_Verdict _resolveOnePath(String path, CitationIndex index) {
  if (_globChars.hasMatch(path)) {
    return _anyMatches(path, index.paths) || _anyMatches(path, index.dirs)
        ? _resolves
        : const _Fails('matches no tracked path.');
  }
  final isDirName = path.endsWith('/') && path.indexOf('/') == path.length - 1;
  if (isDirName) {
    return index.dirs.any((d) => d == path || d.endsWith('/$path'))
        ? _resolves
        : const _Fails('names no tracked directory.');
  }
  return index.paths.contains(path) || index.dirs.contains(path)
      ? _resolves
      : const _Fails('is not a tracked file or directory from the repo root.');
}

/// A path pattern as the body of a regular expression.
String _globToRegExp(String glob) {
  final out = StringBuffer();
  for (var i = 0; i < glob.length; i++) {
    final c = glob[i];
    if (c == '*' && i + 1 < glob.length && glob[i + 1] == '*') {
      out.write('.*');
      i++;
    } else if (c == '*') {
      out.write('[^/]*');
    } else if (c == '[' || c == '<') {
      final close = glob.indexOf(c == '[' ? ']' : '>', i);
      if (close == -1) {
        out.write(RegExp.escape(c));
        continue;
      }
      out.write('[^/]+');
      i = close;
    } else {
      out.write(RegExp.escape(c));
    }
  }
  return out.toString();
}

/// The identifiers in Dart [source] outside comments and string literals.
/// Interpolated code counts.
Set<String> dartCodeNames(String source) {
  final names = <String>{};
  _DartScanner(source, names).code(0, untilBrace: false);
  return names;
}

/// Walks Dart source well enough to tell code from comments and strings.
class _DartScanner {
  _DartScanner(this.s, this.names);

  final String s;
  final Set<String> names;

  static bool _isStart(int c) =>
      (c >= 0x61 && c <= 0x7a) || // a-z
      (c >= 0x41 && c <= 0x5a) || // A-Z
      c == 0x5f || // _
      c == 0x24; // $

  static bool _isPart(int c) => _isStart(c) || (c >= 0x30 && c <= 0x39);

  int _at(int i) => i < s.length ? s.codeUnitAt(i) : -1;

  /// Scans code from [i]. With [untilBrace], it is the code of an
  /// interpolation and ends after the `}` that closes it. Returns the index
  /// after what it scanned.
  int code(int i, {required bool untilBrace}) {
    var depth = 0;
    while (i < s.length) {
      final c = s.codeUnitAt(i);
      if (c == 0x2f && _at(i + 1) == 0x2f) {
        // `//`
        final end = s.indexOf('\n', i);
        i = end == -1 ? s.length : end;
      } else if (c == 0x2f && _at(i + 1) == 0x2a) {
        i = _blockComment(i);
      } else if (c == 0x27 || c == 0x22) {
        i = _string(i, raw: false);
      } else if (_isStart(c)) {
        final start = i;
        while (i < s.length && _isPart(s.codeUnitAt(i))) {
          i++;
        }
        final name = s.substring(start, i);
        if (name == 'r' && (_at(i) == 0x27 || _at(i) == 0x22)) {
          i = _string(i, raw: true);
        } else {
          names.add(name);
        }
      } else {
        if (untilBrace && c == 0x7b) depth++;
        if (untilBrace && c == 0x7d) {
          if (depth == 0) return i + 1;
          depth--;
        }
        i++;
      }
    }
    return i;
  }

  /// Skips a block comment, which nests in Dart.
  int _blockComment(int i) {
    var depth = 0;
    while (i < s.length) {
      if (s.startsWith('/*', i)) {
        depth++;
        i += 2;
      } else if (s.startsWith('*/', i)) {
        depth--;
        i += 2;
        if (depth == 0) return i;
      } else {
        i++;
      }
    }
    return i;
  }

  /// Skips the string literal whose opening quote is at [i], scanning its
  /// interpolations as code.
  int _string(int i, {required bool raw}) {
    final quote = s[i];
    final close = s.startsWith(quote * 3, i) ? quote * 3 : quote;
    i += close.length;
    while (i < s.length) {
      if (s.startsWith(close, i)) return i + close.length;
      final c = s.codeUnitAt(i);
      if (!raw && c == 0x5c) {
        // `\`
        i += 2;
      } else if (!raw && c == 0x24 && _at(i + 1) == 0x7b) {
        // `${`
        i = code(i + 2, untilBrace: true);
      } else if (!raw && c == 0x24 && _isStart(_at(i + 1))) {
        final start = ++i;
        while (i < s.length && _isPart(s.codeUnitAt(i)) && s[i] != r'$') {
          i++;
        }
        names.add(s.substring(start, i));
      } else if (close.length == 1 && c == 0x0a) {
        return i; // An unterminated single-line string ends at the line.
      } else {
        i++;
      }
    }
    return i;
  }
}

/// The index of this checkout: the files git tracks that are on disk, and the
/// names in the tracked Dart files under lib/ and test/ and in every package
/// `.dart_tool/package_config.json` resolves (the Flutter SDK's `sky_engine`
/// among them, which holds `dart:core`).
CitationIndex _repoIndex() {
  final ls = Process.runSync('git', ['ls-files', '-z']);
  if (ls.exitCode != 0) fail('git ls-files failed: ${ls.stderr}');
  // git lists the index, so a file renamed or deleted without git would still
  // be listed: only a tracked file that is on disk counts.
  final paths = (ls.stdout as String)
      .split('\x00')
      .where((p) => p.isNotEmpty && File(p).existsSync())
      .toSet();

  final names = <String>{};
  final packages = <String>{};
  void scan(File file) {
    names.addAll(dartCodeNames(file.readAsStringSync()));
  }

  for (final path in paths) {
    final inScope = path.startsWith('lib/') || path.startsWith('test/');
    if (inScope && path.endsWith('.dart')) scan(File(path));
  }
  final configFile = File('.dart_tool/package_config.json');
  final config = jsonDecode(configFile.readAsStringSync()) as Map;
  for (final package in config['packages'] as List) {
    packages.add(package['name'] as String);
    final root = configFile.uri.resolve(package['rootUri'] as String);
    final lib = Directory.fromUri(
        root.resolve(package['packageUri'] as String? ?? 'lib/'));
    if (package['name'] == 'privacy_gui' || !lib.existsSync()) continue;
    for (final file in lib.listSync(recursive: true).whereType<File>()) {
      if (file.path.endsWith('.dart')) scan(file);
    }
  }
  return CitationIndex(paths: paths, names: names, packages: packages);
}

void main() {
  test('every citation in the rule docs resolves', () {
    final index = _repoIndex();
    final checked = <String, int>{};
    final failures = <CitationFailure>[];
    for (final doc in _ruleDocs) {
      final report = checkCitations(doc, File(doc).readAsStringSync(), index);
      checked[doc] = report.checked;
      failures.addAll(report.failures);
    }

    expect(checked.values, everyElement(greaterThan(0)),
        reason: 'A doc read no citations, so this test checked nothing in it. '
            'Is it still at that path, and still Markdown? $checked');
    expect(failures, isEmpty,
        reason:
            '${failures.length} of ${checked.values.reduce((a, b) => a + b)} '
            'citations do not resolve ($checked):\n'
            '${failures.join('\n')}\n\n'
            'Fix each citation, or point it at the real file. A span that is '
            'not a reference to this repo (a word, a command, another repo, a '
            'path in the Flutter SDK) is written without backticks.');
  });

  test('the code scanner reads names outside comments and strings', () {
    const source = r'''
// LineComment
/* BlockComment /* Nested */ StillComment */
/// DocComment
final a = 'StringName ${Interp.member} $simple';
final b = r'RawName $notInterp';
final c = """Triple
Multi ${'Inner'} $tail""";
class RealName {}
''';

    final names = dartCodeNames(source);

    expect(
        names,
        containsAll(<String>[
          'final', 'a', 'Interp', 'member', 'simple', 'b', 'c', 'tail', //
          'class', 'RealName',
        ]));
    for (final hidden in [
      'LineComment',
      'BlockComment',
      'Nested',
      'StillComment',
      'DocComment',
      'StringName',
      'RawName',
      'notInterp',
      'Triple',
      'Multi',
      'Inner',
      'r',
    ]) {
      expect(names, isNot(contains(hidden)), reason: hidden);
    }
  });

  group('checker', () {
    final index = CitationIndex(
      paths: {'lib/core/errors/service_error.dart', 'README.md'},
      names: {},
    );

    test('a path that is not tracked fails, naming the doc, line and citation',
        () {
      final report = checkCitations(
        'rules.md',
        'First line.\n'
            'See `lib/core/errors/service_error.dart`.\n'
            'See `lib/core/errors/gone.dart`.\n',
        index,
      );

      expect(report.checked, 2);
      expect(report.failures, hasLength(1));
      expect(report.failures.single.toString(),
          startsWith('rules.md:3: `lib/core/errors/gone.dart`'));
    });

    test('a fenced code block is not read', () {
      final report = checkCitations(
        'rules.md',
        '```dart\n'
            '// see `lib/core/errors/gone.dart`\n'
            '```\n'
            'See `README.md/`.\n',
        index,
      );

      expect(report.checked, 1);
      expect(report.failures.single.line, 4);
    });

    test('a bare file name resolves to the root file or to the only one', () {
      final repo = CitationIndex(
        paths: {
          'lib/core/usp/errors/usp_error.dart',
          'pubspec.yaml',
          'plugins/widgets/pubspec.yaml',
          'lib/a/models.dart',
          'lib/b/models.dart',
          '.fvmrc',
        },
        names: {},
      );

      final report = checkCitations(
        'rules.md',
        '`usp_error.dart` `pubspec.yaml` `.fvmrc`\n'
            '`dmz_service.dart` `models.dart`',
        repo,
      );

      expect(report.checked, 5);
      expect(report.failures.map((f) => '${f.citation}: ${f.reason}'), [
        'dmz_service.dart: no tracked file has this name.',
        'models.dart: names 2 tracked files and none at the root; '
            'write its path.',
      ]);
    });

    test('a type member that looks like a file name resolves as a name', () {
      final repo = CitationIndex(
        paths: {},
        names: {'AppSpacing', 'md', 'router', 'dart'},
      );

      final report = checkCitations(
          'rules.md', '`AppSpacing.md` `dmz_service.dart` `router.dart`', repo);

      // Only a type's member: files are snake_case (Article III), so a
      // snake_case name no file has is a missing file, whatever names its parts
      // happen to match.
      expect(report.failures.map((f) => '${f.citation}: ${f.reason}'), [
        'dmz_service.dart: no tracked file has this name.',
        'router.dart: no tracked file has this name.',
      ]);
    });

    test('a file name with a placeholder matches at least one file name', () {
      final repo = CitationIndex(
        paths: {
          'test/mocks/test_data/dmz_test_data.dart',
          'test/mocks/test_data/scenes/dmz_scene_data.dart',
        },
        names: {},
      );

      final report = checkCitations(
        'rules.md',
        '`[feature]_test_data.dart` `*_scene_data.dart` `<x>_test_data.dart` '
            '`[feature]_gone.dart`',
        repo,
      );

      expect(report.checked, 4);
      expect(report.failures.map((f) => '${f.citation}: ${f.reason}'),
          ['[feature]_gone.dart: matches no tracked file name.']);
    });

    test('a package name resolves when the repo depends on it', () {
      final repo = CitationIndex(
        paths: {},
        names: {},
        packages: {'go_router', 'mocktail'},
      );

      final report =
          checkCitations('rules.md', '`go_router` `mocktail` `freezed`', repo);

      expect(report.failures.map((f) => f.citation), ['freezed']);
    });

    group('a name', () {
      final code = CitationIndex(
        paths: {},
        names: {
          'UspClient', 'ref', 'watch', 'AsyncNotifier', 'const', 'notifier', //
          'UspRefusalReason', 'fromErrorMessage', 'UspDmzNotifier',
          'immediateAdd', 'Semantics', 'identifier', 'AsyncValue', 'override',
        },
      );

      test('resolves when each part occurs in Dart code', () {
        final report = checkCitations(
          'rules.md',
          [
            'UspClient', 'ref.watch', 'ref.watch()', 'AsyncNotifier', 'const',
            '.notifier', 'UspRefusalReason.fromErrorMessage(String)',
            'Semantics(identifier:)', 'identifier:', '@override',
            'AsyncValue<T>',
            // A placeholder or `*` in a name matches any name of that shape.
            '[Feature]Notifier', 'immediate*',
          ].map((c) => '`$c`').join(' '),
          code,
        );

        expect(report.failures, isEmpty);
        expect(report.checked, 13);
      });

      test('fails when a part occurs in no Dart code', () {
        final report = checkCitations(
          'rules.md',
          '`UspService` `ref.listenManual` `[Feature]Service`',
          code,
        );

        expect(report.failures.map((f) => '${f.citation}: ${f.reason}'), [
          'UspService: occurs in no Dart code in lib/, test/ or a package.',
          'ref.listenManual: `listenManual` occurs in no Dart code in lib/, '
              'test/ or a package.',
          '[Feature]Service: matches no name in Dart code in lib/, test/ or '
              'a package.',
        ]);
      });

      test('a command, a version, a flag or a tag alone is not a citation', () {
        final report = checkCitations(
          'rules.md',
          [
            'flutter test --tags ui', '3.47.2', 'kebab-case', '--plain-name',
            "'\$e'", '480,1280', '[USP]', 'force=none',
            // A space makes it a command or an expression, path or not.
            'dart tools/x.dart', 'base: "./assets/"',
          ].map((c) => '`$c`').join(' '),
          code,
        );

        expect(report.checked, 0);
      });
    });

    group('a path with a placeholder or a glob', () {
      final repo = CitationIndex(
        paths: {
          'lib/page/dmz/services/usp_dmz_service.dart',
          'lib/page/dmz/providers/usp_dmz_notifier.dart',
          'test/mocks/test_data/dmz_test_data.dart',
          'web/usp_client.js',
          'web/usp_client.d.ts',
          'openspec/AGENTS.md',
          'README.md',
        },
        names: {},
      );

      List<String> failing(List<String> citations) => checkCitations(
            'rules.md',
            citations.map((c) => '`$c`').join('\n'),
            repo,
          ).failures.map((f) => f.citation).toList();

      test('resolves when it matches a tracked path', () {
        expect(
            failing([
              'lib/page/[feature]/services/',
              'lib/page/<feature>/services/',
              'lib/page/*/providers/',
              'lib/**/usp_dmz_service.dart',
              'test/mocks/test_data/[feature]_test_data.dart',
              'web/usp_client.*',
              'web/usp_client.{js,d.ts}',
              'lib/page/dmz/services|providers/',
              // A directory name alone: one anywhere in the repo.
              'providers/',
              // OpenSpec's `@/` and a leading `./` are the repo root.
              '@/openspec/AGENTS.md',
              './README.md',
            ]),
            isEmpty);
      });

      test('fails when nothing matches, or one of its expansions is missing',
          () {
        expect(
            failing([
              'lib/page/[feature]/views/',
              'web/usp_client.{js,wasm}',
              'lib/page/dmz/services|views/',
              'views/',
              // Two segments are read from the root.
              'dmz/services/',
              '/api/v1/subscription',
            ]),
            [
              'lib/page/[feature]/views/',
              'web/usp_client.{js,wasm}',
              'lib/page/dmz/services|views/',
              'views/',
              'dmz/services/',
              '/api/v1/subscription',
            ]);
      });
    });
  });
}
