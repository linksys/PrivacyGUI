import 'package:test/test.dart';

import 'mock_scanner.dart';

const _spec = 'test/mocks/mockito_specs/foo_notifier_spec.dart';
const _copy = 'test/mocks/foo_notifier_mocks.dart';
const _test = 'test/page/foo/views/foo_view_test.dart';

void main() {
  group('specs', () {
    test('a spec with @GenerateNiceMocks is not a violation', () {
      final violations = findMockViolations({
        _spec: '@GenerateNiceMocks([MockSpec<FooNotifier>()])\n'
            'void main() {}\n',
      });

      expect(violations, isEmpty);
    });

    test('a spec with @GenerateMocks is a violation', () {
      final violations = findMockViolations({
        _spec: '@GenerateMocks([FooNotifier])\nvoid main() {}\n',
      });

      expect(violations, {'$_spec: @GenerateMocks, not @GenerateNiceMocks'});
    });

    test('an annotation on an import counts too', () {
      final violations = findMockViolations({
        _spec: '@GenerateMocks([FooNotifier])\n'
            "import 'package:mockito/annotations.dart';\n",
      });

      expect(violations, {'$_spec: @GenerateMocks, not @GenerateNiceMocks'});
    });

    test('an annotation through an import prefix counts too', () {
      final violations = findMockViolations({
        _spec: '@m.GenerateMocks([FooNotifier])\nvoid main() {}\n',
        _test: '@m.GenerateNiceMocks([MockSpec<FooService>()])\n'
            'void main() {}\n',
      });

      expect(violations, {
        '$_spec: @GenerateMocks, not @GenerateNiceMocks',
        '$_test: @GenerateNiceMocks outside test/mocks/mockito_specs/',
      });
    });

    test('a test that generates its own mocks is a violation', () {
      final violations = findMockViolations({
        _test: '@GenerateNiceMocks([MockSpec<FooService>()])\n'
            'void main() {}\n',
      });

      expect(violations,
          {'$_test: @GenerateNiceMocks outside test/mocks/mockito_specs/'});
    });

    test('what build_runner writes is left out', () {
      final violations = findMockViolations({
        'test/page/foo/views/foo_view_test.mocks.dart':
            'class MockFooService extends _i1.Mock {}\n',
      });

      expect(violations, isEmpty);
    });
  });

  group('mocks', () {
    test('a mock copied into test/mocks/ is not a violation', () {
      final violations = findMockViolations({
        _copy: 'class MockFooNotifier extends _i2.Notifier<_i3.FooState>\n'
            '    with _i1.Mock\n'
            '    implements _i4.FooNotifier {}\n'
            'class MockFooRepository extends _i1.Mock\n'
            '    implements _i2.FooRepository {}\n',
      });

      expect(violations, isEmpty);
    });

    test('a mock written by hand in a test is a violation', () {
      final violations = findMockViolations({
        _test: 'class _MockFooRepository extends Mock implements '
            'FooRepository {}\n',
      });

      expect(
          violations, {'$_test -> _MockFooRepository: a mock written by hand'});
    });
    test(
        'a notifier mock written by hand in a test, with Mock mixed in, is a '
        'violation', () {
      final violations = findMockViolations({
        _test: 'class MockFooNotifier extends Notifier<int>\n'
            '    with Mock\n'
            '    implements FooNotifier {}\n',
      });

      expect(violations, {'$_test -> MockFooNotifier: a mock written by hand'});
    });

    test('a mock declared as a class alias is checked too', () {
      final violations = findMockViolations({
        _test: 'class MockFooRepository = Object with Mock\n'
            '    implements FooRepository;\n'
            'class MockBarRepository = Object with Mock\n'
            '    implements FooRepository;\n',
      });

      expect(violations, {
        '$_test -> MockFooRepository: a mock written by hand',
        '$_test -> MockBarRepository: a mock written by hand',
        '$_test -> MockBarRepository: named as a mock, but not one',
      });
    });
  });

  group('stubs', () {
    test('a stub named as a mock is a violation', () {
      final violations = findMockViolations({
        _test:
            'class MockFooSuccessNotifier extends FooNotifier with Mock {}\n',
      });

      expect(violations, {
        '$_test -> MockFooSuccessNotifier: named as a mock, but not one',
      });
    });

    test('a class named as a mock that implements another class is one too',
        () {
      final violations = findMockViolations({
        _copy:
            'class MockFooNotifier extends _i1.Mock implements BarNotifier {}\n',
      });

      expect(violations,
          {'$_copy -> MockFooNotifier: named as a mock, but not one'});
    });

    test(
        'a class whose name only begins with the letters Mock is not named '
        'as a mock', () {
      final violations = findMockViolations({
        _test: 'class MockupData {}\n',
      });

      expect(violations, isEmpty);
    });

    test('a stub not named as a mock is not a violation', () {
      final violations = findMockViolations({
        _test: 'class SucceedingFooNotifier extends FooNotifier with Mock {}\n'
            'class FakeFooRepository extends Fake implements FooRepository {}\n',
      });

      expect(violations, isEmpty);
    });
  });
}
