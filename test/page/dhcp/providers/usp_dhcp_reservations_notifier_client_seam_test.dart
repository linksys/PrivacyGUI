import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/models/dhcp_reservation_ui_model.dart';
import 'package:privacy_gui/page/dhcp/providers/usp_dhcp_reservations_notifier.dart';
import 'package:privacy_gui/page/dhcp/services/usp_dhcp_service.dart';

import '../../../mocks/test_data/local_network_test_data.dart';
import '../../../mocks/test_data/usp_add_refusal_test_data.dart';
import '../../../util/refusal_seam.dart';

class _MockUspClient extends Mock implements UspClient {}

/// The dashboard card's and Device Detail's single-row writes, from the
/// notifier down to the transport: what `UspClient` is asked to delete or set
/// for a reservation the service read.
///
/// The notifier's own tests mock the service, so a change in how a row is
/// identified between notifier and service (#2168 2.1) would rewrite their
/// verifications. These run the real service, read the row through it, and
/// assert only on `UspClient` calls. Written before the change.
///
/// [idOf] is the one line that follows the model's row-identity field; every
/// assertion is on paths and values that do not change.
void main() {
  // The row identity the card and Device Detail pass to the notifier.
  Object idOf(DhcpReservationUIModel r) => r.rowId!;

  late _MockUspClient usp;
  late ProviderContainer container;

  const ok = {
    'success': true,
    'result': {'data': <String, dynamic>{}},
  };

  setUp(() {
    usp = _MockUspClient();
    when(() => usp.get(any()))
        .thenAnswer((_) async => LocalNetworkTestData.reservationsResponse([
              ('AA:BB:CC:DD:EE:01', '192.168.1.101', true),
              ('AA:BB:CC:DD:EE:02', '192.168.1.102', true),
            ]));
    when(() => usp.delete(any())).thenAnswer((_) async => ok);
    when(() => usp.set(any())).thenAnswer((_) async => ok);
    container = ProviderContainer(overrides: [
      uspClientProvider.overrideWith((ref) => usp),
      mutationGateProvider.overrideWithValue(MutationGate()),
    ]);
    addTearDown(container.dispose);
  });

  Future<DhcpReservationUIModel> secondRow() async =>
      (await container.read(uspDhcpServiceProvider).fetchReservations())[1];

  dynamic notifier() => container.read(uspDhcpReservationsProvider.notifier);

  const lan = LocalNetworkTestData.lanPool;

  test('delete asks the transport to delete exactly that row', () async {
    final row = await secondRow();

    await notifier().immediateDelete(idOf(row));

    final deleted = verify(() => usp.delete(captureAny())).captured.single;
    expect(deleted, ['${lan}StaticAddress.6.']);
  });

  test('toggle writes only Enable, on exactly that row', () async {
    final row = await secondRow();

    await notifier().immediateToggle(idOf(row), false);

    final written = verify(() => usp.set(captureAny())).captured.single;
    expect(written, {'${lan}StaticAddress.6.Enable': false});
  });

  // #2169: what a refused write shows and logs. Written before the USP
  // failure types are replaced, and it needs no edit after.
  group('a write the router refuses', () {
    Future<DhcpReservationUIModel> second(WidgetTester tester) async {
      late DhcpReservationUIModel row;
      await tester.runAsync(() async => row = await secondRow());
      return row;
    }

    testWidgets('a toggle refused as a whole', (tester) async {
      final row = await second(tester);
      answerSets(usp, setRefused('${lan}StaticAddress.6.Enable', code: 7004));

      final seen = await refusalOf(
          tester, () => notifier().immediateToggle(idOf(row), false));

      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            'DHCP toggle failed: Device.DHCPv4.Server.Pool.4.StaticAddress.6.Enable: Request denied',
      ));
    });

    testWidgets('a toggle refused in part', (tester) async {
      final row = await second(tester);
      answerSets(
          usp,
          setPartlyRefused('${lan}StaticAddress.6.Enable',
              code: 7004, written: {'${lan}StaticAddress.5.Enable': 'false'}));

      final seen = await refusalOf(
          tester, () => notifier().immediateToggle(idOf(row), false));

      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            '(Partial) DHCP toggle partial failure: Device.DHCPv4.Server.Pool.4.StaticAddress.6.Enable: Request denied',
      ));
    });

    testWidgets('an add refused with a check dhcpmngr names', (tester) async {
      when(() => usp.add(any())).thenAnswer((_) async =>
          UspAddRefusalTestData.refusedAsAWhole(
              table: '${lan}StaticAddress.',
              refusedParam: 'Yiaddr',
              message: 'IP address conflicts with existing entries'));

      final seen = await refusalOf(
          tester,
          () => notifier()
              .immediateAdd(mac: 'AA:BB:CC:DD:EE:09', ip: '192.168.1.102'));

      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            'Invalid input: IP address conflicts with existing entries: IP address conflicts with existing entries',
      ));
    });

    testWidgets('an add refused with a code alone', (tester) async {
      when(() => usp.add(any())).thenAnswer((_) async =>
          UspAddRefusalTestData.refusedAsAWhole(
              table: '${lan}StaticAddress.',
              errorCode: 7004,
              refusedParam: 'Yiaddr',
              message: 'Invalid value'));

      final seen = await refusalOf(
          tester,
          () => notifier()
              .immediateAdd(mac: 'AA:BB:CC:DD:EE:09', ip: '192.168.1.109'));

      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            'DHCP add failed: Device.DHCPv4.Server.Pool.4.StaticAddress.{i}.Yiaddr: Invalid value',
      ));
    });
  });
}
