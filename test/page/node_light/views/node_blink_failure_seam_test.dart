import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';
import 'package:privacy_gui/page/node_light/views/node_blink_control.dart';

import '../../../mocks/test_data/node_light_test_data.dart';
import '../../../mocks/test_data/usp_envelope_test_data.dart';
import '../../../util/refusal_seam.dart';

class _MockUspClient extends Mock implements UspClient {}

/// What the blink control says when the router refuses a blink, for the
/// error the real [UspNodeLightService] throws (#2169).
///
/// ledsmngr answers 9007 for an agent it can no longer reach, and the control
/// names that as the node being unreachable; any other refusal keeps the
/// app-wide message. The view reads the code today. Written before that
/// moves into the service, and it needs no edit after.
void main() {
  const led = NodeLightTestData.ledTable;
  const agent = NodeLightTestData.agentMac;
  const agentDe = NodeLightTestData.agentDataElements;

  Future<RefusalSeen> blinkRefused(WidgetTester tester, int code) async {
    final usp = _MockUspClient();
    when(() => usp.get(any()))
        .thenAnswer((_) async => NodeLightTestData.rows());
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer((_) async => UspEnvelopeTestData.parameterErrors(
              {'${led}3.Enable': (code: code, message: 'Invalid value')},
              success: false,
            ));
    final error = await errorOf(
        tester,
        () => UspNodeLightService(usp)
            .setBlink(NodeLightTestData.target(agent, agentDe), on: true));
    final context = await englishContext(tester);
    return (
      message: nodeBlinkFailureText(context, 'Garage', error as ServiceError),
      logged: '$error',
    );
  }

  testWidgets('a 9007 says the node could not be reached', (tester) async {
    final seen = await blinkRefused(tester, 9007);

    expect(seen, (
      message: 'Garage could not be reached, so its light did not blink.',
      logged: 'Blink start failed: Device.LEDs.LED.3.Enable: Invalid value',
    ));
  });

  testWidgets('another refusal keeps the app-wide message', (tester) async {
    final seen = await blinkRefused(tester, 7004);

    expect(seen, (
      message:
          'Garage: The value entered is not valid. Please check and try again.',
      logged: 'Blink start failed: Device.LEDs.LED.3.Enable: Invalid value',
    ));
  });
}
