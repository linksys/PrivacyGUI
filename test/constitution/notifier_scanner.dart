import 'package:analyzer/dart/ast/ast.dart';

import 'source_scan.dart';

/// Finds the `…State` classes that break `constitution.md` 4.2: a `…State`
/// class that a notifier holds extends `Equatable` and lists every field in
/// `props`.
///
/// [sources] maps repo-relative paths (`lib/...`) to Dart source. A class that
/// does not extend `Equatable` reads `<file> -> <class>`; a field left out of
/// `props` reads `<file> -> <class>.<field>`.
Set<String> findStateEqualityViolations(Map<String, String> sources) {
  final classes = _classesIn(sources);
  final held = {
    for (final declared in classes.values.expand((all) => all))
      if (_heldState(declared.node) case final state?
          when state.endsWith('State'))
        state,
  };
  final violations = <String>{};
  for (final state in held) {
    for (final declared in classes[state] ?? const <_Declared>[]) {
      if (!_isEquatable(declared.node, classes, {})) {
        violations.add('${declared.path} -> $state');
        continue;
      }
      final props = _propsGetter(declared.node);
      // An Equatable without its own `props` inherits them, and the class
      // that declares them is checked where a notifier holds it.
      if (props == null) continue;
      final listed = namesIn(props);
      for (final field in _instanceFields(declared.node)) {
        if (!listed.contains(field)) {
          violations.add('${declared.path} -> $state.$field');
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
/// [sources] maps repo-relative paths (`lib/...`) to Dart source. Each
/// violation reads `<file> -> <name>: <what is wrong>`.
Set<String> findNotifierNamingViolations(Map<String, String> sources) {
  final classes = _classesIn(sources);
  final violations = <String>{};
  for (final declared in classes.values.expand((all) => all)) {
    final name = declared.node.name.lexeme;
    if (_isNotifier(declared.node, classes, {}) && !name.endsWith('Notifier')) {
      violations.add('${declared.path} -> $name: does not end in Notifier');
    }
  }
  sources.forEach((path, source) {
    for (final declaration in parseDart(source)
        .declarations
        .whereType<TopLevelVariableDeclaration>()) {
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

typedef _Declared = ({String path, ClassDeclaration node});

/// Every class in [sources], by name. Two files may declare the same name.
Map<String, List<_Declared>> _classesIn(Map<String, String> sources) {
  final classes = <String, List<_Declared>>{};
  sources.forEach((path, source) {
    for (final node
        in parseDart(source).declarations.whereType<ClassDeclaration>()) {
      (classes[node.name.lexeme] ??= []).add((path: path, node: node));
    }
  });
  return classes;
}

/// The name of the state [node] holds, when it extends a Riverpod notifier
/// directly.
String? _heldState(ClassDeclaration node) {
  final superclass = node.extendsClause?.superclass;
  if (superclass == null || !_notifierBases.contains(superclass.name2.lexeme)) {
    return null;
  }
  final arguments = superclass.typeArguments?.arguments;
  if (arguments == null || arguments.isEmpty) return null;
  final state = arguments.first;
  return state is NamedType ? state.name2.lexeme : null;
}

/// Whether [node] extends a Riverpod notifier, directly or through classes in
/// [classes].
bool _isNotifier(ClassDeclaration node, Map<String, List<_Declared>> classes,
        Set<String> seen) =>
    _extendsAny(node, _notifierBases, classes, seen);

/// Whether [node] extends `Equatable` or mixes in `EquatableMixin`, directly
/// or through classes in [classes].
bool _isEquatable(ClassDeclaration node, Map<String, List<_Declared>> classes,
    Set<String> seen) {
  final mixins = node.withClause?.mixinTypes ?? const <NamedType>[];
  if (mixins.any((mixin) => mixin.name2.lexeme == 'EquatableMixin')) {
    return true;
  }
  return _extendsAny(node, {'Equatable'}, classes, seen,
      also: (base) => _isEquatable(base, classes, seen));
}

bool _extendsAny(ClassDeclaration node, Set<String> bases,
    Map<String, List<_Declared>> classes, Set<String> seen,
    {bool Function(ClassDeclaration base)? also}) {
  final superclass = node.extendsClause?.superclass.name2.lexeme;
  if (superclass == null || !seen.add(superclass)) return false;
  if (bases.contains(superclass)) return true;
  return (classes[superclass] ?? const <_Declared>[]).any((base) =>
      also?.call(base.node) ??
      _extendsAny(base.node, bases, classes, seen, also: also));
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
/// `AsyncNotifierProvider.family<…>(…)`, and so on.
bool _isNotifierProvider(Expression initializer) {
  final names = switch (initializer) {
    // Without resolution, `NotifierProvider.autoDispose` may parse as an
    // import prefix and a type, so both are read.
    InstanceCreationExpression(:final constructorName) => [
        constructorName.type.importPrefix?.name.lexeme,
        constructorName.type.name2.lexeme,
      ],
    MethodInvocation(:final target, :final methodName) => [
        target == null ? methodName.name : _leftmostName(target),
      ],
    _ => const <String?>[],
  };
  return names.any((name) => name != null && _notifierProvider.hasMatch(name));
}

String? _leftmostName(Expression expression) => switch (expression) {
      SimpleIdentifier(:final name) => name,
      PrefixedIdentifier(:final prefix) => prefix.name,
      PropertyAccess(:final target?) => _leftmostName(target),
      _ => null,
    };
