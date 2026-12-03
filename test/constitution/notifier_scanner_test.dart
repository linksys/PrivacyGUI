import 'package:test/test.dart';

import 'notifier_scanner.dart';

const _provider = 'lib/page/foo/providers/foo_provider.dart';
const _state = 'lib/page/foo/providers/foo_state.dart';

/// A notifier that holds [state], in the file 5.1 asks for.
String _notifierOf(String state, {String base = 'Notifier'}) =>
    'class FooNotifier extends $base<$state> {}\n';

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
        _provider: 'class FooNotifier extends Notifier<FooState> {}\n'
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

    test('a notifier in a comment holds nothing', () {
      final violations = findStateEqualityViolations({
        _provider: '// class FooNotifier extends Notifier<FooState> {}\n',
        _state: 'class FooState {}\n',
      });

      expect(violations, isEmpty);
    });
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
