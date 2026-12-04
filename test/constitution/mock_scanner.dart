import 'package:analyzer/dart/ast/ast.dart';

import 'source_scan.dart';

/// Where 3.6 keeps the mock specs.
const _specs = 'test/mocks/mockito_specs/';

/// Finds the mocks and stubs in [sources] that break `constitution.md` 3.6:
///
/// - a mock is generated, from a spec in `test/mocks/mockito_specs/` that
///   uses `@GenerateNiceMocks`;
/// - a mock that is not generated or copied into `test/mocks/` is written by
///   hand: a class that extends `Mock` and implements the class it mocks;
/// - a class named `Mock[ClassName]` implements `ClassName`. A class that
///   extends the real class and mixes in `Mock`, to fix part of its
///   behaviour, is a stub, and its name does not start with `Mock`.
///
/// [sources] maps repo-relative paths (`test/...`) to Dart source. The files
/// `build_runner` writes, `*.mocks.dart`, are left out. Each violation reads
/// `<file>: <annotation>` or `<file> -> <class>: <what is wrong>`.
Set<String> findMockViolations(Map<String, String> sources) {
  final violations = <String>{};
  sources.forEach((path, source) {
    if (path.endsWith('.mocks.dart')) return;
    final unit = parseDart(source);
    for (final annotation in _annotationsOf(unit)) {
      final name = annotation.name.name;
      if (name != 'GenerateMocks' && name != 'GenerateNiceMocks') continue;
      if (!path.startsWith(_specs)) {
        violations.add('$path: @$name outside $_specs');
      } else if (name == 'GenerateMocks') {
        violations.add('$path: @GenerateMocks, not @GenerateNiceMocks');
      }
    }
    for (final node in unit.declarations.whereType<ClassDeclaration>()) {
      final name = node.name.lexeme;
      final superclass = node.extendsClause?.superclass.name2.lexeme;
      final implemented = {
        for (final type
            in node.implementsClause?.interfaces ?? const <NamedType>[])
          type.name2.lexeme,
      };
      if (!path.startsWith('test/mocks/') &&
          superclass == 'Mock' &&
          implemented.isNotEmpty) {
        violations.add('$path -> $name: a mock written by hand');
      }
      if (name.startsWith('Mock') &&
          !implemented.contains(name.substring('Mock'.length))) {
        violations.add('$path -> $name: named as a mock, but not one');
      }
    }
  });
  return violations;
}

/// The annotations on [unit]'s directives and top-level declarations, where
/// mockito's annotations go.
Iterable<Annotation> _annotationsOf(CompilationUnit unit) => [
      for (final directive in unit.directives) ...directive.metadata,
      for (final declaration in unit.declarations) ...declaration.metadata,
    ];
