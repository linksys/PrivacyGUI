import 'package:analyzer/dart/ast/ast.dart';

import 'source_scan.dart';

/// A class, and the file that declares it.
typedef DeclaredClass = ({String path, ClassDeclaration node});

/// The libraries of the scanned sources, and which classes a file sees, as
/// Dart resolves a name: the library's own declarations and its parts', then
/// what it imports and what those export, with `show`, `hide` and import
/// prefixes.
class Libraries {
  Libraries(Map<String, String> sources) {
    sources.forEach((path, source) => units[path] = parseDart(source));
    units.forEach((path, unit) {
      for (final part in unit.directives.whereType<PartDirective>()) {
        final uri = part.uri.stringValue;
        final target = uri == null ? null : resolveUri(path, uri);
        if (target != null) _libraryOfPart[target] = path;
      }
    });
    units.forEach((path, unit) {
      for (final node in unit.declarations.whereType<ClassDeclaration>()) {
        final declared = (path: path, node: node);
        classes.add(declared);
        (_declared[(_libraryOf(path), node.name.lexeme)] ??= []).add(declared);
      }
    });
  }

  /// Every file, parsed.
  final units = <String, CompilationUnit>{};

  /// Every class.
  final classes = <DeclaredClass>[];

  final _libraryOfPart = <String, String>{};
  final _declared = <(String, String), List<DeclaredClass>>{};

  String _libraryOf(String path) => _libraryOfPart[path] ?? path;

  /// The classes named [name] that code in [from] refers to, through
  /// [prefix] when it has one. A name the library declares itself shadows
  /// its imports.
  List<DeclaredClass> resolve(String name, String? prefix,
      {required String from}) {
    final library = _libraryOf(from);
    if (prefix == null) {
      final own = _declared[(library, name)];
      if (own != null) return own;
    }
    return [
      for (final import in _directives<ImportDirective>(library))
        if (import.prefix?.name == prefix && _shows(import, name))
          for (final target in _targets(library, import))
            ..._exported(target, name, {}),
    ];
  }

  /// The classes named [name] that [library] declares or exports.
  List<DeclaredClass> _exported(String library, String name, Set<String> seen) {
    if (!seen.add(library)) return const [];
    final own = _declared[(library, name)];
    if (own != null) return own;
    return [
      for (final export in _directives<ExportDirective>(library))
        if (_shows(export, name))
          for (final target in _targets(library, export))
            ..._exported(target, name, seen),
    ];
  }

  Iterable<T> _directives<T extends NamespaceDirective>(String library) =>
      units[library]?.directives.whereType<T>() ?? const [];

  /// The files [directive] names, conditional ones included, that are among
  /// the scanned sources.
  Iterable<String> _targets(String library, NamespaceDirective directive) => [
        directive.uri.stringValue,
        for (final configuration in directive.configurations)
          configuration.uri.stringValue,
      ]
          .whereType<String>()
          .map((uri) => resolveUri(library, uri))
          .whereType<String>()
          .where(units.containsKey);

  /// Whether [directive]'s `show` and `hide` let [name] through.
  static bool _shows(NamespaceDirective directive, String name) =>
      directive.combinators.every((combinator) => switch (combinator) {
            ShowCombinator(:final shownNames) =>
              shownNames.any((shown) => shown.name == name),
            HideCombinator(:final hiddenNames) =>
              !hiddenNames.any((hidden) => hidden.name == name),
          });
}

/// Whether [declared] extends one of [bases], directly or through the classes
/// it resolves to. [also] is asked of each class on the way.
bool extendsAnyOf(DeclaredClass declared, Set<String> bases,
    Libraries libraries, Set<DeclaredClass> seen,
    {bool Function(DeclaredClass base)? also}) {
  if (!seen.add(declared)) return false;
  final superclass = declared.node.extendsClause?.superclass;
  if (superclass == null) return false;
  if (bases.contains(superclass.name2.lexeme)) return true;
  return libraries
      .resolve(superclass.name2.lexeme, superclass.importPrefix?.name.lexeme,
          from: declared.path)
      .any((base) =>
          also?.call(base) ??
          extendsAnyOf(base, bases, libraries, seen, also: also));
}

/// A class that code creates: its [name], and the import [prefix] it is
/// named through, if any. [Libraries.resolve] takes both.
typedef CreatedClass = ({String name, String? prefix});

/// The class [expression] creates: `A()`, `const A()`, `new A()`, or the
/// same through an import prefix, `p.A()`. An unresolved parse may read a
/// creation without `new` or `const` as a call of `A`, or of `A` on `p`.
CreatedClass? createdClass(Expression expression) => switch (expression) {
      InstanceCreationExpression(:final constructorName) => (
          name: constructorName.type.name2.lexeme,
          prefix: constructorName.type.importPrefix?.name.lexeme,
        ),
      MethodInvocation(target: null, :final methodName)
          when _isClassName(methodName.name) =>
        (name: methodName.name, prefix: null),
      MethodInvocation(
        target: SimpleIdentifier(name: final prefix),
        :final methodName
      )
          when _isClassName(methodName.name) && !_isClassName(prefix) =>
        (name: methodName.name, prefix: prefix),
      _ => null,
    };

bool _isClassName(String name) => name.startsWith(RegExp('[A-Z]'));
