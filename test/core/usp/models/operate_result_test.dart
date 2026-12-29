import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/models/operate_result.dart';

void main() {
  // ---------------------------------------------------------------------------
  // OperateResult
  // ---------------------------------------------------------------------------
  group('OperateResult', () {
    test('constructor stores fields', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: 'abc-123',
        status: 'Complete',
        outputArgs: {'SuccessCount': '5'},
      );
      expect(result.commandName, 'IPPing()');
      expect(result.commandKey, 'abc-123');
      expect(result.status, 'Complete');
      expect(result.outputArgs, {'SuccessCount': '5'});
    });

    test('isComplete true when status=Complete', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: '',
        status: 'Complete',
        outputArgs: {},
      );
      expect(result.isComplete, isTrue);
    });

    test('isComplete false when status=Error', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: '',
        status: 'Error',
        outputArgs: {},
      );
      expect(result.isComplete, isFalse);
    });

    test('isError true when status=Error', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: '',
        status: 'Error',
        outputArgs: {},
      );
      expect(result.isError, isTrue);
    });

    test('isError false when status=Complete', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: '',
        status: 'Complete',
        outputArgs: {},
      );
      expect(result.isError, isFalse);
    });

    test('toString contains commandName and status', () {
      final result = OperateResult(
        commandName: 'TraceRoute()',
        commandKey: 'key-1',
        status: 'Complete',
        outputArgs: {'a': '1', 'b': '2'},
      );
      final str = result.toString();
      expect(str, contains('TraceRoute()'));
      expect(str, contains('Complete'));
      expect(str, contains('2 params'));
    });

    test('empty outputArgs works', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: '',
        status: 'Complete',
        outputArgs: {},
      );
      expect(result.outputArgs.length, 0);
    });

    test('const constructor works', () {
      const result = OperateResult(
        commandName: 'IPPing()',
        commandKey: '',
        status: 'Complete',
        outputArgs: {},
      );
      expect(result.commandName, 'IPPing()');
    });

    test('refused defaults to whether a code was named', () {
      // So that a hand-built result — a test, a fake — still reads as a refusal
      // when it names a code, without every construction site having to know
      // about the flag. Only the SSE parser passes it explicitly, because only
      // the parser saw whether `cmd_failure` was there.
      const named = OperateResult(
        commandName: 'Download()',
        commandKey: 'k',
        status: 'Error',
        outputArgs: {},
        errorCode: '7004',
      );
      expect(named.refused, isTrue);
      expect(named.isFailure, isTrue);

      const plain = OperateResult(
        commandName: 'Download()',
        commandKey: 'k',
        status: 'Complete',
        outputArgs: {},
      );
      expect(plain.refused, isFalse);
      expect(plain.isFailure, isFalse);
    });

    test('refused overrides the inference — a refusal with no code', () {
      const result = OperateResult(
        commandName: 'Download()',
        commandKey: 'k',
        status: 'Error',
        outputArgs: {},
        errorMessage: 'not permitted',
        refused: true,
      );
      expect(result.isFailure, isTrue);
      expect(result.errorCode, isNull);
    });
  });
}
