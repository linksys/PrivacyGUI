// #2049 item 5: Guardian says the router is offline, and the app waits for it.
//
// THE MEASUREMENT (QA Guardian, M60 2.0.5.26120404, 2026-12-08, router WAN
// down): about 97 s after the router dropped, every `actions/usp` request was
// answered `400 {"code":"INVALID_REQUEST","errorMessage":"USP Device offline"}`
// in under a second. The notification stream noticed nothing: Guardian kept
// sending its heartbeats, and the app entered recovery only at the stream's
// scheduled close, 10 minutes after it opened (3 minutes after the router
// dropped, that time). Until then every page read failed with "Something went
// wrong".
//
// THE FIX THESE TESTS PIN. `UspClient` tells `onDeviceOffline` when a request
// gets that answer, so the connection layer can enter the same recovery wait
// the stream would have. Any other answer tells it nothing.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';

import '../../../mocks/test_data/usp_envelope_test_data.dart';
import '../mocks.dart';

const _path = 'Device.DeviceInfo.SerialNumber';

/// One call per verb that resolves an envelope.
final _commands = <String, Future<Object?> Function(UspClient)>{
  'get': (c) => c.get([_path]),
  'set': (c) => c.set({'Device.X.Enable': 'true'}),
  'set (batch)': (c) => c.set({'Device.X.Enable': 'true', 'Device.Y': '1'}),
  'setOrdered': (c) => c.setOrdered([
        [
          {'Device.X.Enable': 'true'}
        ]
      ]),
  'add': (c) => c.add([
        {'path': 'Device.NAT.PortMapping.'}
      ]),
  'delete': (c) => c.delete(['Device.NAT.PortMapping.1.']),
  'operate': (c) => c.operate('Device.Reboot()'),
  'operate without the 401 retry': (c) =>
      c.operate('Device.Reboot()', retryOnAuthFailure: false),
};

UnauthenticatedTransport _answering(int status, String? body) =>
    UnauthenticatedTransport(rejections: 0)
      ..failWithHttp = (status: status, body: body);

void main() {
  group('UspClient - Guardian says the router is offline', () {
    for (final MapEntry(key: verb, value: send) in _commands.entries) {
      test('$verb tells onDeviceOffline once, and still fails', () async {
        final client = UspClient.withTransport(
            _answering(400, UspEnvelopeTestData.guardianDeviceOfflineBody));
        var told = 0;
        client.onDeviceOffline = () => told++;

        await expectLater(
            send(client), throwsA(predicate((e) => '$e'.contains('HTTP 400'))));

        expect(told, 1);
      });
    }

    for (final (name, status, body) in [
      (
        'a replaced session',
        400,
        UspEnvelopeTestData.guardianSessionExpiredBody
      ),
      ('a 400 without a body', 400, null),
      (
        'Guardian\'s 500 before it notices',
        500,
        UspEnvelopeTestData.guardianInternalErrorBody,
      ),
    ]) {
      test('$name tells it nothing', () async {
        final client = UspClient.withTransport(_answering(status, body));
        var told = 0;
        client.onDeviceOffline = () => told++;

        await expectLater(client.get([_path]), throwsA(anything));

        expect(told, 0);
      });
    }

    test('an answer for a connection since replaced tells it nothing',
        () async {
      // The supersession rule a 401 already follows: Remote Assistance rebinds
      // the façade for a new support session, which may be for another router.
      final old = _answering(400, UspEnvelopeTestData.guardianDeviceOfflineBody)
        ..requestGate = Completer<void>();
      final client = UspClient.withTransport(old);
      var told = 0;
      client.onDeviceOffline = () => told++;

      final inFlight = client.get([_path]);
      client.rebindTransport(UnauthenticatedTransport(rejections: 0),
          baseUrl: 'https://two');
      old.requestGate!.complete();

      await expectLater(inFlight, throwsA(anything));
      expect(told, 0);
    });

    test('a listener that throws does not replace the request\'s failure',
        () async {
      final client = UspClient.withTransport(
          _answering(400, UspEnvelopeTestData.guardianDeviceOfflineBody));
      client.onDeviceOffline = () => throw StateError('listener broke');

      await expectLater(client.get([_path]),
          throwsA(predicate((e) => '$e'.contains('USP Device offline'))));
    });
  });
}
