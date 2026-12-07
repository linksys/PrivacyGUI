import 'package:test/test.dart';

import 'notifier_scanner.dart';

const _provider = 'lib/page/foo/providers/foo_provider.dart';
const _state = 'lib/page/foo/providers/foo_state.dart';

/// The import of [_state] from [_provider].
const _importState = "import 'foo_state.dart';\n";

/// A notifier that holds [state], in the file 5.1 asks for, which imports
/// [_state].
String _notifierOf(String state, {String base = 'Notifier'}) =>
    '${_importState}class FooNotifier extends $base<$state> {}\n';

void main() {
  group('state equality (4.2)', () {
    test(
        'a …State a notifier holds that does not extend Equatable is a '
        'violation', () {
      final violations = findStateEqualityViolations({
        _provider: _notifierOf('FooState'),
        _state: 'class FooState {\n  final int count;\n}\n',
      });

      expect(violations, {'$_state -> FooState'});
    });

    test('a …State that extends Equatable and lists every field is not', () {
      final violations = findStateEqualityViolations({
        _provider: _notifierOf('FooState'),
        _state: 'class FooState extends Equatable {\n'
            '  final int count;\n'
            '  final String? name;\n'
            '  @override\n'
            '  List<Object?> get props => [count, name];\n'
            '}\n',
      });

      expect(violations, isEmpty);
    });

    test('a field left out of props is a violation', () {
      final violations = findStateEqualityViolations({
        _provider: _notifierOf('FooState'),
        _state: 'class FooState extends Equatable {\n'
            '  final int count;\n'
            '  final String? name;\n'
            '  @override\n'
            '  List<Object?> get props => [count];\n'
            '}\n',
      });

      expect(violations, {'$_state -> FooState.name'});
    });

    test('props written as a block are read too', () {
      final violations = findStateEqualityViolations({
        _provider: _notifierOf('FooState'),
        _state: 'class FooState extends Equatable {\n'
            '  final int count;\n'
            '  @override\n'
            '  List<Object?> get props {\n'
            '    return [count];\n'
            '  }\n'
            '}\n',
      });

      expect(violations, isEmpty);
    });

    test('a static field need not be in props', () {
      final violations = findStateEqualityViolations({
        _provider: _notifierOf('FooState'),
        _state: 'class FooState extends Equatable {\n'
            '  static const empty = 0;\n'
            '  @override\n'
            '  List<Object?> get props => [];\n'
            '}\n',
      });

      expect(violations, isEmpty);
    });

    test('Equatable through a base class, or EquatableMixin, counts', () {
      final violations = findStateEqualityViolations({
        _provider:
            '${_importState}class FooNotifier extends Notifier<FooState> {}\n'
                'class BarNotifier extends Notifier<BarState> {}\n',
        _state: 'abstract class BaseState extends Equatable {}\n'
            'class FooState extends BaseState {\n'
            '  @override\n'
            '  List<Object?> get props => [];\n'
            '}\n'
            'class BarState with EquatableMixin {\n'
            '  @override\n'
            '  List<Object?> get props => [];\n'
            '}\n',
      });

      expect(violations, isEmpty);
    });

    for (final base in [
      'AsyncNotifier',
      'AutoDisposeNotifier',
      'AutoDisposeAsyncNotifier',
      'FamilyNotifier',
    ]) {
      test('a state held by an $base counts', () {
        final violations = findStateEqualityViolations({
          _provider: _notifierOf('FooState', base: base),
          _state: 'class FooState {}\n',
        });

        expect(violations, {'$_state -> FooState'});
      });
    }

    test('a nullable state counts', () {
      final violations = findStateEqualityViolations({
        _provider: _notifierOf('FooState?'),
        _state: 'class FooState {}\n',
      });

      expect(violations, {'$_state -> FooState'});
    });

    test(
        'a …State no notifier holds, and a model a notifier holds, are not '
        'checked', () {
      final violations = findStateEqualityViolations({
        _provider: _notifierOf('AppSettings'),
        _state: 'class FooState {}\nclass AppSettings {}\n',
      });

      expect(violations, isEmpty);
    });

    group('which class a notifier holds', () {
      test('is the one its file sees, not another of the same name', () {
        final violations = findStateEqualityViolations({
          _provider: _notifierOf('FooState'),
          _state: 'class FooState extends Equatable {\n'
              '  @override\n'
              '  List<Object?> get props => [];\n'
              '}\n',
          'lib/page/bar/models/foo_state.dart': 'class FooState {}\n',
        });

        expect(violations, isEmpty);
      });

      test('is found through a barrel that exports it', () {
        final violations = findStateEqualityViolations({
          _provider: "import '../_foo.dart';\n"
              'class FooNotifier extends Notifier<FooState> {}\n',
          'lib/page/foo/_foo.dart': "export 'providers/foo_state.dart';\n",
          _state: 'class FooState {}\n',
        });

        expect(violations, {'$_state -> FooState'});
      });

      test('is found through a package import and a part', () {
        final violations = findStateEqualityViolations({
          _provider: "import 'package:privacy_gui/page/foo/foo.dart';\n"
              'class FooNotifier extends Notifier<FooState> {}\n',
          'lib/page/foo/foo.dart': "part 'foo_state_part.dart';\n",
          'lib/page/foo/foo_state_part.dart':
              "part of 'foo.dart';\nclass FooState {}\n",
        });

        expect(violations, {'lib/page/foo/foo_state_part.dart -> FooState'});
      });

      test('is not one an import hides, or does not show', () {
        final violations = findStateEqualityViolations({
          _provider: "import 'a.dart' hide FooState;\n"
              "import 'b.dart' show BarState;\n"
              "import 'c.dart';\n"
              'class FooNotifier extends Notifier<FooState> {}\n',
          'lib/page/foo/providers/a.dart': 'class FooState {}\n',
          'lib/page/foo/providers/b.dart': 'class FooState {}\n',
          'lib/page/foo/providers/c.dart':
              'class FooState extends Equatable {\n'
                  '  @override\n'
                  '  List<Object?> get props => [];\n'
                  '}\n',
        });

        expect(violations, isEmpty);
      });

      test('is reported when its file sees no class of that name', () {
        final violations = findStateEqualityViolations({
          _provider: 'class FooNotifier extends Notifier<FooState> {}\n',
          _state: 'class FooState {}\n',
        });

        expect(violations, {'$_provider -> FooState: not found'});
      });

      test('reaches Equatable through a base class in another file', () {
        final violations = findStateEqualityViolations({
          _provider: _notifierOf('FooState'),
          _state: "import 'base_state.dart';\n"
              'class FooState extends BaseState {\n'
              '  @override\n'
              '  List<Object?> get props => [];\n'
              '}\n',
          'lib/page/foo/providers/base_state.dart':
              'abstract class BaseState extends Equatable {}\n',
        });

        expect(violations, isEmpty);
      });
    });

    group('a notifier built on a base of lib/', () {
      const base = 'lib/page/foo/providers/foo_base.dart';

      test('holds the type it passes a generic base', () {
        final violations = findStateEqualityViolations({
          base: 'abstract class FooBase<S> extends Notifier<S> {}\n',
          _provider: "import 'foo_base.dart';\n"
              '${_importState}class FooNotifier extends FooBase<FooState> {}\n',
          _state: 'class FooState {}\n',
        });

        expect(violations, {'$_state -> FooState'});
      });

      test('holds what a base names, through every base in between', () {
        final violations = findStateEqualityViolations({
          base: '${_importState}abstract class FooBase<T, S> extends '
              'Notifier<S> {}\n'
              'abstract class FooMiddle<S> extends FooBase<int, S> {}\n',
          _provider: "import 'foo_base.dart';\n"
              '${_importState}class FooNotifier extends FooMiddle<FooState> {}\n',
          _state: 'class FooState {}\n',
        });

        expect(violations, {'$_state -> FooState'});
      });

      test('holds the state of a base that is not generic', () {
        final violations = findStateEqualityViolations({
          base: '${_importState}abstract class FooBase extends '
              'Notifier<FooState> {}\n',
          _provider: "import 'foo_base.dart';\n"
              'class FooNotifier extends FooBase {}\n',
          _state: 'class FooState {}\n',
        });

        expect(violations, {'$_state -> FooState'});
      });

      test('a generic base on its own holds no state to check', () {
        final violations = findStateEqualityViolations({
          base: 'abstract class FooBase<TState> extends Notifier<TState> {}\n',
        });

        expect(violations, isEmpty);
      });
    });

    test('a notifier in a comment holds nothing', () {
      final violations = findStateEqualityViolations({
        _provider: '// class FooNotifier extends Notifier<FooState> {}\n',
        _state: 'class FooState {}\n',
      });

      expect(violations, isEmpty);
    });
  });

  group('state management (4.1)', () {
    const router = 'lib/route/router_provider.dart';

    test('a StateNotifier is a violation', () {
      final violations = findStateManagementViolations({
        _provider: 'class FooNotifier extends StateNotifier<int> {}\n',
      });

      expect(violations, {'$_provider -> FooNotifier: a StateNotifier'});
    });

    test(
        'a ChangeNotifier passed as refreshListenable through a variable is '
        'allowed', () {
      final violations = findStateManagementViolations({
        router: 'final routerProvider = Provider<GoRouter>((ref) {\n'
            '  final router = RouterNotifier(ref);\n'
            '  return GoRouter(refreshListenable: router);\n'
            '});\n'
            'class RouterNotifier extends ChangeNotifier {}\n',
      });

      expect(violations, isEmpty);
    });

    test(
        'a ChangeNotifier passed to a framework allows that class, not '
        'another of the same name', () {
      const other = 'lib/page/bar/providers/bar_provider.dart';
      final violations = findStateManagementViolations({
        router: "import 'package:privacy_gui/page/foo/providers/"
            "foo_provider.dart' as foo;\n"
            'final routerProvider = Provider<GoRouter>((ref) {\n'
            '  final router = foo.RouterNotifier(ref);\n'
            '  return GoRouter(refreshListenable: router);\n'
            '});\n',
        _provider: 'class RouterNotifier extends ChangeNotifier {}\n',
        other: 'class RouterNotifier extends ChangeNotifier {}\n',
      });

      expect(violations, {
        '$other -> RouterNotifier: a ChangeNotifier no framework API takes',
      });
    });

    test('a ChangeNotifier created as a builder\'s listenable is allowed', () {
      final violations = findStateManagementViolations({
        _provider: 'Widget build() => ListenableBuilder(\n'
            '    listenable: FieldsListenable(), builder: (_, __) => x);\n'
            'class FieldsListenable with ChangeNotifier {}\n',
      });

      expect(violations, isEmpty);
    });

    for (final (name, declaration) in [
      ('extends', 'class FooModel extends ChangeNotifier {}'),
      ('mixes in', 'class FooModel with ChangeNotifier {}'),
      (
        'extends a ValueNotifier',
        'class FooModel extends ValueNotifier<int> {}'
      ),
      (
        'extends one through a base of lib/',
        'abstract class BaseModel extends ChangeNotifier {}\n'
            'class FooModel extends BaseModel {}'
      ),
    ]) {
      test(
          'a class that $name ChangeNotifier, and that nothing passes to a '
          'framework, is a violation', () {
        final violations = findStateManagementViolations({
          _provider: '$declaration\n',
        });

        expect(
            violations,
            contains(
                '$_provider -> FooModel: a ChangeNotifier no framework API takes'));
      });
    }

    for (final provider in [
      'StateNotifierProvider<FooNotifier, int>((ref) => FooNotifier())',
      'StateNotifierProvider.autoDispose<FooNotifier, int>((ref) => x)',
      'ChangeNotifierProvider<FooModel>((ref) => FooModel())',
    ]) {
      test('${provider.split('<').first} is a violation', () {
        final violations = findStateManagementViolations({
          _provider: 'final fooProvider = $provider;\n',
        });

        expect(violations, {
          '$_provider -> fooProvider: a ${provider.split(RegExp('[<.]')).first}',
        });
      });
    }
  });

  group('notifier names (5.2)', () {
    test('a notifier class that does not end in Notifier is a violation', () {
      final violations = findNotifierNamingViolations({
        _provider: 'class FooProvider extends Notifier<FooState> {}\n',
      });

      expect(
          violations, {'$_provider -> FooProvider: does not end in Notifier'});
    });

    test('a class that extends a notifier of lib/ is a notifier too', () {
      final violations = findNotifierNamingViolations({
        _provider: 'abstract class BaseFooNotifier extends Notifier<int> {}\n'
            'class FooService extends BaseFooNotifier {}\n',
      });

      expect(
          violations, {'$_provider -> FooService: does not end in Notifier'});
    });

    test('a base of another file counts where the file is imported', () {
      final violations = findNotifierNamingViolations({
        'lib/page/foo/providers/foo_base.dart':
            'abstract class FooBaseNotifier extends Notifier<int> {}\n',
        'lib/page/bar/bar.dart': 'class FooBaseNotifier {}\n',
        _provider: "import 'foo_base.dart';\n"
            'class FooService extends FooBaseNotifier {}\n',
        'lib/page/bar/bar_service.dart': "import 'bar.dart';\n"
            'class BarService extends FooBaseNotifier {}\n',
      });

      expect(
          violations, {'$_provider -> FooService: does not end in Notifier'});
    });

    test('a class that is not a notifier may end in anything', () {
      final violations = findNotifierNamingViolations({
        _provider: 'class FooService {}\nclass FooState extends Equatable {}\n',
      });

      expect(violations, isEmpty);
    });

    test('a provider named …NotifierProvider is a violation', () {
      final violations = findNotifierNamingViolations({
        _provider: 'final fooNotifierProvider =\n'
            '    NotifierProvider<FooNotifier, int>(() => FooNotifier());\n',
      });

      expect(violations, {
        '$_provider -> fooNotifierProvider: not named …Provider without '
            'Notifier',
      });
    });

    test('a provider that does not end in Provider is a violation', () {
      final violations = findNotifierNamingViolations({
        _provider:
            'final foo = NotifierProvider<FooNotifier, int>(FooNotifier.new);\n',
      });

      expect(violations,
          {'$_provider -> foo: not named …Provider without Notifier'});
    });
  });

  group('provider files (5.1)', () {
    const notifierFile = 'lib/page/foo/providers/foo_notifier.dart';

    for (final initializer in [
      'NotifierProvider<FooNotifier, int>(() => FooNotifier())',
      'NotifierProvider.autoDispose<FooNotifier, int>(FooNotifier.new)',
      'AsyncNotifierProvider<FooNotifier, int>(FooNotifier.new)',
      'AsyncNotifierProvider.autoDispose.family<FooNotifier, int, String>'
          '(FooNotifier.new)',
      'AutoDisposeNotifierProvider<FooNotifier, int>(FooNotifier.new)',
      'r.NotifierProvider<FooNotifier, int>(FooNotifier.new)',
      'r.NotifierProvider.autoDispose<FooNotifier, int>(FooNotifier.new)',
    ]) {
      test(
          '${initializer.split('<').first} outside a *_provider.dart file is '
          'a violation', () {
        final violations = findNotifierNamingViolations({
          notifierFile: 'final fooProvider = $initializer;\n',
        });

        expect(violations,
            {'$notifierFile -> fooProvider: not in a *_provider.dart file'});
      });
    }

    test('a notifier provider in a *_provider.dart file is not', () {
      final violations = findNotifierNamingViolations({
        _provider: 'final fooProvider =\n'
            '    NotifierProvider<FooNotifier, int>(() => FooNotifier());\n',
      });

      expect(violations, isEmpty);
    });

    test('a plain Provider or StateProvider is not a notifier provider', () {
      final violations = findNotifierNamingViolations({
        notifierFile: 'final fooRepository = Provider((ref) => Foo());\n'
            'final fooFlag = StateProvider<bool>((ref) => false);\n',
      });

      expect(violations, isEmpty);
    });

    test('a provider in a comment is not a provider', () {
      final violations = findNotifierNamingViolations({
        notifierFile: '// final fooProvider = NotifierProvider<FooNotifier, '
            'int>(FooNotifier.new);\n',
      });

      expect(violations, isEmpty);
    });
  });
}
