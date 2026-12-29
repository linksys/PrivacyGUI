import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/data/row_id.dart';

/// [RowId] carries no USP knowledge: equality is whatever identity the service
/// gave it, and the value it prints is the one the service handed out.
void main() {
  test('equal when the identities are, whatever the values', () {
    const a = RowId.fromService('A', identity: 'same');
    const b = RowId.fromService('B', identity: 'same');
    const c = RowId.fromService('A', identity: 'other');

    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(c));
  });

  test('works as a map key and in a set', () {
    const a = RowId.fromService('A', identity: 'x');
    const b = RowId.fromService('B', identity: 'x');

    expect(<RowId, int>{a: 1}[b], 1);
    expect({a, b}, hasLength(1));
  });

  test('prints the value the service handed out, as the String did', () {
    const id = RowId.fromService('Device.X.1.', identity: 'whatever');

    expect(id.toString(), 'Device.X.1.');
    expect('$id', 'Device.X.1.');
  });

  test('is not equal to the String it replaced', () {
    const id = RowId.fromService('Device.X.1.', identity: 'Device.X.1.');

    // ignore: unrelated_type_equality_checks
    expect(id == 'Device.X.1.', isFalse);
  });
}
