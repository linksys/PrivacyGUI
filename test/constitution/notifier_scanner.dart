import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'libraries.dart';
import 'source_scan.dart';

/// Finds the `…State` classes that break `constitution.md` 4.2: a `…State`
/// class that a notifier holds extends `Equatable` and lists every field in
/// `props`.
///
/// A notifier holds the first type argument of the Riverpod notifier it
/// extends, directly or through classes of [sources] in between: for
/// `FooNotifier extends FooBase<FooState>` with
/// `FooBase<S> extends Notifier<S>`, that is `FooState`. The state is the
/// class of that name that the notifier's file sees, as Dart resolves the
/// name: its own library, then what it imports and what those export.
///
/// [sources] maps repo-relative paths (`lib/...`) to Dart source.
/// - A class that does not extend `Equatable` reads `<file> -> <class>`.
/// - A field left out of `props` reads `<file> -> <class>.<field>`.
/// - A `…State` that the notifier's file cannot see reads
///   `<notifier file> -> <class>: not found`, so a state the scan cannot
///   find is reported, not skipped.
Set<String> findStateEqualityViolations(Map<String, String> sources) {
  final libraries = Libraries(sources);
  final checked = <DeclaredClass>{};
  final violations = <String>{};
  for (final declared in libraries.classes) {
    final held = _heldState(declared, libraries, {});
    if (held == null || !held.name.endsWith('State')) continue;
    // A generic base holds its own type parameter; its subclasses name the
    // state.
    if (held.from == declared.path &&
        _typeParameters(declared.node).contains(held.name)) {
      continue;
    }
    final states = libraries.resolve(held.name, held.prefix, from: held.from);
    if (states.isEmpty) {
      violations.add('${held.from} -> ${held.name}: not found');
      continue;
    }
    for (final state in states) {
      if (!checked.add(state)) continue;
      final name = state.node.name.lexeme;
      if (!_isEquatable(state, libraries, {})) {
        violations.add('${state.path} -> $name');
        continue;
      }
      final props = _propsGetter(state.node);
      // An Equatable without its own `props` inherits them, and the class
      // that declares them is checked where a notifier holds it.
      if (props == null) continue;
      final listed = namesIn(props);
      for (final field in _instanceFields(state.node)) {
        if (!listed.contains(field)) {
          violations.add('${state.path} -> $name.$field');
        }
      }
    }
  }
  return violations;
}

/// Finds the notifiers and notifier providers whose names break
/// `constitution.md` 5.1 and 5.2:
///
/// - a file that declares a notifier provider is `*_provider.dart` (5.1);
/// - a notifier class ends in `Notifier` (5.2);
/// - a notifier's provider ends in `Provider` and has no `Notifier` in its
///   name (5.2).
///
/// A notifier is a class that extends a Riverpod notifier, directly or
/// through classes of [sources], resolved as [findStateEqualityViolations]
/// resolves them.
///
/// [sources] maps repo-relative paths (`lib/...`) to Dart source. Each
/// violation reads `<file> -> <name>: <what is wrong>`.
Set<String> findNotifierNamingViolations(Map<String, String> sources) {
  final libraries = Libraries(sources);
  final violations = <String>{};
  for (final declared in libraries.classes) {
    final name = declared.node.name.lexeme;
    if (_isNotifier(declared, libraries, {}) && !name.endsWith('Notifier')) {
      violations.add('${declared.path} -> $name: does not end in Notifier');
    }
  }
  libraries.units.forEach((path, unit) {
    for (final declaration
        in unit.declarations.whereType<TopLevelVariableDeclaration>()) {
      for (final variable in declaration.variables.variables) {
        final initializer = variable.initializer;
        if (initializer == null || !_isNotifierProvider(initializer)) continue;
        final name = variable.name.lexeme;
        if (!path.endsWith('_provider.dart')) {
          violations.add('$path -> $name: not in a *_provider.dart file');
        }
        if (!name.endsWith('Provider') || name.contains('Notifier')) {
          violations
              .add('$path -> $name: not named …Provider without Notifier');
        }
      }
    }
  });
  return violations;
}

/// Finds the state holders that break `constitution.md` 4.1:
///
/// - a class that extends `StateNotifier`, or extends or mixes in
///   `ChangeNotifier` or `ValueNotifier`, directly or through classes of
///   [sources]. A `ChangeNotifier` is allowed where [sources] pass an instance
///   of it to a framework API that takes a `Listenable`: as
///   `refreshListenable:` (`go_router`), `listenable:` or `animation:`
///   (Flutter's builders);
/// - a `StateNotifierProvider` or a `ChangeNotifierProvider`.
///
/// [sources] maps repo-relative paths (`lib/...`) to Dart source. Each
/// violation reads `<file> -> <name>: <what it is>`.
Set<String> findStateManagementViolations(Map<String, String> sources) {
  final libraries = Libraries(sources);
  final listenables = <DeclaredClass>{};
  libraries.units.forEach((path, unit) {
    unit.accept(_ListenableCollector(path, libraries, listenables));
  });
  final violations = <String>{};
  for (final declared in libraries.classes) {
    final name = declared.node.name.lexeme;
    if (extendsAnyOf(declared, {'StateNotifier'}, libraries, {})) {
      violations.add('${declared.path} -> $name: a StateNotifier');
    } else if (_isChangeNotifier(declared, libraries, {}) &&
        !listenables.contains(declared)) {
      violations.add(
          '${declared.path} -> $name: a ChangeNotifier no framework API takes');
    }
  }
  libraries.units.forEach((path, unit) {
    for (final declaration
        in unit.declarations.whereType<TopLevelVariableDeclaration>()) {
      for (final variable in declaration.variables.variables) {
        final initializer = variable.initializer;
        if (initializer == null) continue;
        for (final provider in const [
          'StateNotifierProvider',
          'ChangeNotifierProvider',
        ]) {
          if (_calls(initializer, provider)) {
            violations.add('$path -> ${variable.name.lexeme}: a $provider');
          }
        }
      }
    }
  });
  return violations;
}

const _changeNotifiers = {'ChangeNotifier', 'ValueNotifier'};

bool _isChangeNotifier(
    DeclaredClass declared, Libraries libraries, Set<DeclaredClass> seen) {
  final mixins = declared.node.withClause?.mixinTypes ?? const <NamedType>[];
  if (mixins.any((mixin) => _changeNotifiers.contains(mixin.name2.lexeme))) {
    return true;
  }
  return extendsAnyOf(declared, _changeNotifiers, libraries, seen,
      also: (base) => _isChangeNotifier(base, libraries, seen));
}

/// The framework parameters that take a `Listenable`.
const _listenableParameters = {'refreshListenable', 'listenable', 'animation'};

/// Collects the classes whose instances a file passes as a framework
/// `Listenable`: created in the argument itself, or in the variable the
/// argument names, each resolved from [path] as Dart does. A variable is
/// looked up by its name in the file: an unresolved parse has no scopes.
class _ListenableCollector extends RecursiveAstVisitor<void> {
  _ListenableCollector(this.path, this.libraries, this.classes);

  final String path;
  final Libraries libraries;
  final Set<DeclaredClass> classes;
  final _created = <String, CreatedClass>{};

  @override
  void visitCompilationUnit(CompilationUnit node) {
    node.accept(_CreationCollector(_created));
    super.visitCompilationUnit(node);
  }

  @override
  void visitNamedExpression(NamedExpression node) {
    if (_listenableParameters.contains(node.name.label.name)) {
      final expression = node.expression;
      final created = createdClass(expression) ??
          (expression is SimpleIdentifier ? _created[expression.name] : null);
      if (created case (:final name, :final prefix)) {
        classes.addAll(libraries.resolve(name, prefix, from: path));
      }
    }
    super.visitNamedExpression(node);
  }
}

/// Collects each variable whose initializer creates an instance, with the
/// class it creates.
class _CreationCollector extends RecursiveAstVisitor<void> {
  _CreationCollector(this.created);

  final Map<String, CreatedClass> created;

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final initializer = node.initializer;
    final type = initializer == null ? null : createdClass(initializer);
    if (type != null) created[node.name.lexeme] = type;
    super.visitVariableDeclaration(node);
  }
}

/// Whether [initializer] calls [type] or one of its named constructors, such
/// as `StateNotifierProvider.autoDispose(…)`.
bool _calls(Expression initializer, String type) => switch (initializer) {
      InstanceCreationExpression(:final constructorName) =>
        constructorName.type.name2.lexeme == type ||
            constructorName.type.importPrefix?.name.lexeme == type,
      MethodInvocation(:final target, :final methodName) =>
        methodName.name == type ||
            (target != null && _calleeNames(target).contains(type)),
      _ => false,
    };

/// The Riverpod classes a notifier extends (constitution 4.1). The state it
/// holds is their first type argument.
const _notifierBases = {
  'Notifier',
  'AsyncNotifier',
  'StreamNotifier',
  'AutoDisposeNotifier',
  'AutoDisposeAsyncNotifier',
  'AutoDisposeStreamNotifier',
  'FamilyNotifier',
  'FamilyAsyncNotifier',
  'FamilyStreamNotifier',
  'AutoDisposeFamilyNotifier',
  'AutoDisposeFamilyAsyncNotifier',
  'AutoDisposeFamilyStreamNotifier',
};

/// `NotifierProvider`, `AsyncNotifierProvider` and the like, which hold a
/// notifier, but not `StateNotifierProvider` or `ChangeNotifierProvider`
/// (4.1 does not allow those).
final _notifierProvider =
    RegExp(r'^(AutoDispose)?(Async|Stream)?NotifierProvider(Family)?$');

/// A type a class names: its name and import prefix, and the file that names
/// it, where the name is resolved.
typedef _TypeName = ({String name, String? prefix, String from});

_TypeName? _typeName(TypeAnnotation type, String from) => type is NamedType
    ? (
        name: type.name2.lexeme,
        prefix: type.importPrefix?.name.lexeme,
        from: from,
      )
    : null;

List<String> _typeParameters(ClassDeclaration node) => [
      for (final parameter
          in node.typeParameters?.typeParameters ?? const <TypeParameter>[])
        parameter.name.lexeme,
    ];

/// The state [declared] holds, when it is a notifier: the first type argument
/// of the Riverpod notifier it extends, through any classes in between, with
/// their type parameters replaced by the types [declared] passes them.
_TypeName? _heldState(
    DeclaredClass declared, Libraries libraries, Set<DeclaredClass> seen) {
  if (!seen.add(declared)) return null;
  final superclass = declared.node.extendsClause?.superclass;
  if (superclass == null) return null;
  final arguments =
      superclass.typeArguments?.arguments ?? const <TypeAnnotation>[];
  if (_notifierBases.contains(superclass.name2.lexeme)) {
    return arguments.isEmpty ? null : _typeName(arguments.first, declared.path);
  }
  for (final base in libraries.resolve(
      superclass.name2.lexeme, superclass.importPrefix?.name.lexeme,
      from: declared.path)) {
    final held = _heldState(base, libraries, seen);
    if (held == null) continue;
    final index = held.from == base.path && held.prefix == null
        ? _typeParameters(base.node).indexOf(held.name)
        : -1;
    if (index < 0) return held;
    return index < arguments.length
        ? _typeName(arguments[index], declared.path)
        : null;
  }
  return null;
}

/// Whether [declared] extends a Riverpod notifier, directly or through the
/// classes it resolves to.
bool _isNotifier(
    DeclaredClass declared, Libraries libraries, Set<DeclaredClass> seen) {
  if (!seen.add(declared)) return false;
  final superclass = declared.node.extendsClause?.superclass;
  if (superclass == null) return false;
  if (_notifierBases.contains(superclass.name2.lexeme)) return true;
  return libraries
      .resolve(superclass.name2.lexeme, superclass.importPrefix?.name.lexeme,
          from: declared.path)
      .any((base) => _isNotifier(base, libraries, seen));
}

/// Whether [declared] extends `Equatable` or mixes in `EquatableMixin`,
/// directly or through the classes it resolves to.
bool _isEquatable(
    DeclaredClass declared, Libraries libraries, Set<DeclaredClass> seen) {
  if (!seen.add(declared)) return false;
  final mixins = declared.node.withClause?.mixinTypes ?? const <NamedType>[];
  if (mixins.any((mixin) => mixin.name2.lexeme == 'EquatableMixin')) {
    return true;
  }
  final superclass = declared.node.extendsClause?.superclass;
  if (superclass == null) return false;
  if (superclass.name2.lexeme == 'Equatable') return true;
  return libraries
      .resolve(superclass.name2.lexeme, superclass.importPrefix?.name.lexeme,
          from: declared.path)
      .any((base) => _isEquatable(base, libraries, seen));
}

/// The body of [node]'s own `props` getter.
FunctionBody? _propsGetter(ClassDeclaration node) {
  for (final member in node.members.whereType<MethodDeclaration>()) {
    if (member.isGetter && member.name.lexeme == 'props') return member.body;
  }
  return null;
}

/// The names of [node]'s own instance fields.
Iterable<String> _instanceFields(ClassDeclaration node) sync* {
  for (final member in node.members.whereType<FieldDeclaration>()) {
    if (member.isStatic) continue;
    for (final variable in member.fields.variables) {
      yield variable.name.lexeme;
    }
  }
}

/// Whether [initializer] creates a notifier provider, in any of its forms:
/// `NotifierProvider<…>(…)`, `NotifierProvider.autoDispose<…>(…)`,
/// `AsyncNotifierProvider.family<…>(…)`, and the same through an import
/// prefix, such as `r.NotifierProvider.autoDispose<…>(…)`.
bool _isNotifierProvider(Expression initializer) {
  final names = switch (initializer) {
    // Without resolution, `NotifierProvider.autoDispose` may parse as an
    // import prefix and a type, so both are read.
    InstanceCreationExpression(:final constructorName) => [
        constructorName.type.importPrefix?.name.lexeme,
        constructorName.type.name2.lexeme,
      ],
    MethodInvocation(:final target, :final methodName) => [
        methodName.name,
        if (target != null) ..._calleeNames(target),
      ],
    _ => const <String?>[],
  };
  return names.any((name) => name != null && _notifierProvider.hasMatch(name));
}

/// The names along a callee such as `r.NotifierProvider.autoDispose`.
Iterable<String> _calleeNames(Expression expression) => switch (expression) {
      SimpleIdentifier(:final name) => [name],
      PrefixedIdentifier(:final prefix, :final identifier) => [
          prefix.name,
          identifier.name,
        ],
      PropertyAccess(:final target?, :final propertyName) => [
          ..._calleeNames(target),
          propertyName.name,
        ],
      _ => const [],
    };
