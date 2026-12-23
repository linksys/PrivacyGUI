import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/models/port_forwarding_rule_ui_model.dart';
import 'package:privacy_gui/page/port_forwarding/providers/usp_port_forwarding_page_notifier.dart';
import 'package:privacy_gui/page/port_forwarding/services/usp_port_forwarding_service.dart';

class _MockUspClient extends Mock implements UspClient {}

/// The dashboard card's single-rule toggle, from the notifier down to the
/// transport: what `UspClient` is asked to set for a forwarding rule the
/// service read.
///
/// The notifier's own tests mock the service, so a change in how a rule is
/// identified between notifier and service (#2168 2.1) would rewrite their
/// verifications. This runs the real service, reads the rule through it, and
/// asserts only on `UspClient` calls. Written before the change.
///
/// [idOf] is the one line that follows the model's row-identity field.
void main() {
  // The row identity the card passes to the notifier.
  Object idOf(PortForwardingRuleUIModel r) => r.instancePath!;

  late _MockUspClient usp;
  late ProviderContainer container;

  Map<String, dynamic> mapping(int i, String description) => {
        'Device.NAT.PortMapping.$i.Enable': true,
        'Device.NAT.PortMapping.$i.ExternalPort': 80 + i,
        'Device.NAT.PortMapping.$i.ExternalPortEndRange': 80 + i,
        'Device.NAT.PortMapping.$i.InternalPort': 8080 + i,
        'Device.NAT.PortMapping.$i.InternalClient': '192.168.1.10$i',
        'Device.NAT.PortMapping.$i.Protocol': 'TCP',
        'Device.NAT.PortMapping.$i.Description': description,
      };

  setUp(() {
    usp = _MockUspClient();
    when(() => usp.get(any()))
        .thenAnswer((_) async => {...mapping(1, 'web'), ...mapping(2, 'game')});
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

  test('toggle writes only Enable, on exactly that rule', () async {
    final rules = await container
        .read(uspPortForwardingServiceProvider)
        .fetchForwardingRules();
    final game = rules.singleWhere((r) => r.description == 'game');

    await container
        .read(uspPortForwardingPageProvider.notifier)
        .immediateToggleForwarding(idOf(game) as dynamic, false);

    final written = verify(() => usp.set(captureAny())).captured.single;
    expect(written, {'Device.NAT.PortMapping.2.Enable': false});
  });
}
