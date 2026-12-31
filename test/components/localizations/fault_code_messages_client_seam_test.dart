import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/administration/services/usp_administration_service.dart';

import '../../util/refusal_seam.dart';

class _MockUspClient extends Mock implements UspClient {}

/// Every fault code the message for a refused write is chosen by, and a few it
/// is not: the TR-369 and bbfdm codes, the WASM client's own (9997–9999), a
/// refusal with no named reason (7012), and codes no rule names.
const _codes = [
  7004, 7005, 7006, 9008, 9997, // invalid input
  7016, 7026, 7027, 9005, 9007, // not found
  7022, // command refused
  9001, // unauthorized
  9998, // an answer the client could not decode
  9999, // the client's transport
  7012, 7002, 9000, 0, // no rule
];

/// What a refused write shows for the fault code the router refused it under,
/// when the router names no reason: through the real USP result parser and a
/// real service (Administration's UPnP switch) over a mocked [UspClient], and
/// the real localizer (#2190).
///
/// Pinned on `0395ad2c6` before the fault code is turned into a neutral kind in
/// the USP layer and the localizer stops reading the code.
void main() {
  late _MockUspClient usp;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));
  setUp(() => usp = _MockUspClient());

  const leaf = 'Device.UPnP.Device.Enable';
  Future<void> write() => UspAdministrationService(usp).setUpnpEnabled(true);

  for (final code in _codes) {
    testWidgets('$code, refused as a whole', (tester) async {
      answerSets(usp, setRefused(leaf, code: code));
      final seen = await refusalOf(tester, write);
      _pin('whole', '$code', seen.message);
    });

    testWidgets('$code, refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused(leaf,
              code: code, written: {'Device.UPnP.Device.UPnPIGD': 'true'}));
      final seen = await refusalOf(tester, write);
      _pin('part', '$code', seen.message);
    });
  }
}

void _pin(String kind, String name, String actual) {
  final expected = _expected[kind]?[name];
  expect(expected, isNotNull, reason: 'no expectation for $kind / $name');
  expect(actual, expected);
}

// Read from a run on the base (0395ad2c6). A case missing here fails.
const _expected = <String, Map<String, String>>{
  'whole': {
    '7004': 'The value entered is not valid. Please check and try again.',
    '7005': 'The value entered is not valid. Please check and try again.',
    '7006': 'The value entered is not valid. Please check and try again.',
    '9008': 'The value entered is not valid. Please check and try again.',
    '9997': 'The value entered is not valid. Please check and try again.',
    '7016': 'The requested setting could not be found on the router.',
    '7026': 'The requested setting could not be found on the router.',
    '7027': 'The requested setting could not be found on the router.',
    '9005': 'The requested setting could not be found on the router.',
    '9007': 'The requested setting could not be found on the router.',
    '7022': 'The router refused this command. Please try again in a moment.',
    '9001': 'You do not have permission to perform this action.',
    '9998': 'Something went wrong. Please try again.',
    '9999': 'Network error. Please check your connection and try again.',
    '7012': 'Something went wrong. Please try again.',
    '7002': 'Something went wrong. Please try again.',
    '9000': 'Something went wrong. Please try again.',
    '0': 'Something went wrong. Please try again.',
  },
  'part': {
    '7004': 'The value entered is not valid. Please check and try again.',
    '7005': 'The value entered is not valid. Please check and try again.',
    '7006': 'The value entered is not valid. Please check and try again.',
    '9008': 'The value entered is not valid. Please check and try again.',
    '9997': 'The value entered is not valid. Please check and try again.',
    '7016': 'The requested setting could not be found on the router.',
    '7026': 'The requested setting could not be found on the router.',
    '7027': 'The requested setting could not be found on the router.',
    '9005': 'The requested setting could not be found on the router.',
    '9007': 'The requested setting could not be found on the router.',
    '7022': 'The router refused this command. Please try again in a moment.',
    '9001': 'You do not have permission to perform this action.',
    '9998': 'Something went wrong. Please try again.',
    '9999': 'Network error. Please check your connection and try again.',
    '7012': 'Something went wrong. Please try again.',
    '7002': 'Something went wrong. Please try again.',
    '9000': 'Something went wrong. Please try again.',
    '0': 'Something went wrong. Please try again.',
  },
};
