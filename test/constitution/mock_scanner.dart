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
      final identifier = annotation.name;
      final name = identifier is PrefixedIdentifier
          ? identifier.identifier.name
          : identifier.name;
      if (name != 'GenerateMocks' && name != 'GenerateNiceMocks') continue;
      if (!path.startsWith(_specs)) {
        violations.add('$path: @$name outside $_specs');
      } else if (name == 'GenerateMocks') {
        violations.add('$path: @GenerateMocks, not @GenerateNiceMocks');
      }
    }
    for (final (:name, :mocks, :implemented)
        in unit.declarations.map(_classLine).nonNulls) {
      if (!path.startsWith('test/mocks/') && mocks && implemented.isNotEmpty) {
        violations.add('$path -> $name: a mock written by hand');
      }
      if (name.startsWith(RegExp('Mock[A-Z]')) &&
          !implemented.contains(name.substring('Mock'.length))) {
        violations.add('$path -> $name: named as a mock, but not one');
      }
    }
  });
  return violations;
}

/// A class's name, whether it extends `Mock` or mixes it in, and what it
/// implements, for a class declaration and for a class alias
/// (`class A = B with Mock implements C;`).
({String name, bool mocks, Set<String> implemented})? _classLine(
        CompilationUnitMember member) =>
    switch (member) {
      ClassDeclaration(
        :final name,
        :final extendsClause,
        :final withClause,
        :final implementsClause
      ) =>
        (
          name: name.lexeme,
          mocks: _isMock(extendsClause?.superclass, withClause),
          implemented: _names(implementsClause?.interfaces),
        ),
      ClassTypeAlias(
        :final name,
        :final superclass,
        :final withClause,
        :final implementsClause
      ) =>
        (
          name: name.lexeme,
          mocks: _isMock(superclass, withClause),
          implemented: _names(implementsClause?.interfaces),
        ),
      _ => null,
    };

bool _isMock(NamedType? superclass, WithClause? mixins) =>
    superclass?.name2.lexeme == 'Mock' ||
    _names(mixins?.mixinTypes).contains('Mock');

Set<String> _names(List<NamedType>? types) =>
    {for (final type in types ?? const <NamedType>[]) type.name2.lexeme};

/// The annotations on [unit]'s directives and top-level declarations, where
/// mockito's annotations go.
Iterable<Annotation> _annotationsOf(CompilationUnit unit) => [
      for (final directive in unit.directives) ...directive.metadata,
      for (final declaration in unit.declarations) ...declaration.metadata,
    ];
