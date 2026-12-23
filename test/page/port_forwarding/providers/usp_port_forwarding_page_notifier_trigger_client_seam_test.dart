import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/port_forwarding/models/port_triggering_rule_ui_model.dart';
import 'package:privacy_gui/page/port_forwarding/providers/usp_port_forwarding_page_notifier.dart';
import 'package:privacy_gui/page/port_forwarding/services/usp_port_forwarding_service.dart';

class _MockUspClient extends Mock implements UspClient {}

/// The dashboard card's port-triggering toggle, from the notifier down to the
/// transport: what UspClient is asked to set for a trigger the service read.
/// Written before #2168 changed how a trigger is identified between notifier
/// and service. [idOf] is the one line that follows the model's field.
void main() {
  // The row identity the card passes to the notifier.
  Object idOf(PortTriggeringRuleUIModel r) => r.instancePath!;

  late _MockUspClient usp;
  late ProviderContainer container;

  Map<String, dynamic> trigger(int i, String description) => {
        'Device.NAT.PortTrigger.$i.Enable': true,
        'Device.NAT.PortTrigger.$i.Description': description,
        'Device.NAT.PortTrigger.$i.Port': 20 + i,
        'Device.NAT.PortTrigger.$i.PortEndRange': 20 + i,
        'Device.NAT.PortTrigger.$i.Protocol': 'TCP',
      };

  setUp(() {
    usp = _MockUspClient();
    when(() => usp.get(any()))
        .thenAnswer((_) async => {...trigger(1, 'ftp'), ...trigger(2, 'irc')});
    when(() => usp.set(any())).thenAnswer((_) async => {
          'success': true,
          'result': {'data': <String, dynamic>{}},
        });
    container = ProviderContainer(overrides: [
      uspClientProvider.overrideWith((ref) => usp),
      mutationGateProvider.overrideWithValue(MutationGate()),
    ]);
    addTearDown(container.dispose);
  });

  test('toggle writes only Enable, on exactly that trigger', () async {
    final rules = await container
        .read(uspPortForwardingServiceProvider)
        .fetchTriggeringRules();
    final irc = rules.singleWhere((r) => r.description == 'irc');

    await container
        .read(uspPortForwardingPageProvider.notifier)
        .immediateToggleTriggering(idOf(irc) as dynamic, false);

    final written = verify(() => usp.set(captureAny())).captured.single;
    expect(written, {'Device.NAT.PortTrigger.2.Enable': false});
  });
}
