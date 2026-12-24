import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/ddns/models/ddns_server_ui_model.dart';
import 'package:privacy_gui/page/ddns/models/ddns_update_status.dart';
import 'package:privacy_gui/page/ddns/providers/ddns_status_data_provider.dart';
import 'package:privacy_gui/page/ddns/providers/usp_ddns_notifier.dart';
import 'package:privacy_gui/page/ddns/services/usp_ddns_service.dart';
import 'package:privacy_gui/page/ddns/services/usp_ddns_status_data_service.dart';

import '../../../mocks/test_data/ddns_test_data.dart';
import '../../../util/refusal_seam.dart';

class _MockUspClient extends Mock implements UspClient {}

class _MockStatusService extends Mock implements UspDdnsStatusDataService {}

const _client = 'Device.DynamicDNS.Client.1.';

/// The one line that names a provider's row (#2168). Everything else in this
/// file is the same before and after the row is retyped.
dynamic idOf(DdnsServerUIModel p) => p.rowId;

/// The DDNS page's writes as the router receives them: the real
/// [UspDdnsService] and notifier over a mocked [UspClient]. The page picks a
/// provider by the row the dropdown hands it. Only what reaches
/// [UspClient.set] is asserted (and the providers' E2E keys, which fall back
/// to the row), so retyping the rows (#2168) cannot change what this pins
/// without it failing.
void main() {
  late _MockUspClient usp;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  Future<ProviderContainer> loaded(Map<String, dynamic> ddns) async {
    usp = _MockUspClient();
    when(() => usp.get(any())).thenAnswer((inv) async {
      final paths = inv.positionalArguments.first as List<String>;
      if (paths.contains('Device.IP.Interface.*.Alias')) {
        return {
          'Device.IP.Interface.1.Alias': 'lan',
          'Device.IP.Interface.2.Alias': 'wan',
        };
      }
      return ddns;
    });
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer((_) async => {
              'success': true,
              'result': {'data': <String, dynamic>{}},
            });
    final status = _MockStatusService();
    when(() => status.fetch(fresh: any(named: 'fresh')))
        .thenAnswer((_) async => DdnsUpdateStatus.disabled);
    final c = ProviderContainer(overrides: [
      uspDdnsServiceProvider.overrideWithValue(UspDdnsService(usp)),
      uspDdnsStatusDataServiceProvider.overrideWithValue(status),
      mutationGateProvider.overrideWithValue(MutationGate()),
    ]);
    c.listen(uspDdnsProvider, (_, __) {});
    c.listen(ddnsStatusDataProvider, (_, __) {});
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(c.read(uspDdnsProvider).settings.current.providers, isNotEmpty);
    return c;
  }

  DdnsServerUIModel provider(ProviderContainer c, String name) => c
      .read(uspDdnsProvider)
      .settings
      .current
      .providers
      .firstWhere((p) => p.name == name);

  List<Map<String, dynamic>> sets() => [
        for (final s in verify(() =>
                usp.set(captureAny(), allowPartial: any(named: 'allowPartial')))
            .captured)
          Map<String, dynamic>.from(s as Map),
      ];

  test('choosing another provider writes it, with the new account', () async {
    final c = await loaded(DdnsTestData.configuredResponse());
    final notifier = c.read(uspDdnsProvider.notifier);

    notifier.selectProvider(idOf(provider(c, 'DynDNS')));
    notifier.updateSetting((s) => s.copyWith(
        username: 'new@example.com',
        password: 'new-pass-123',
        hostname: 'new.example.net'));
    await notifier.save();

    expect(sets(), [
      {
        '${_client}Enable': true,
        '${_client}Server': 'Device.DynamicDNS.Server.1',
        '${_client}Interface': 'Device.IP.Interface.2',
        '${_client}Username': 'new@example.com',
        '${_client}Password': 'new-pass-123',
        '${_client}Hostname.1.Enable': true,
        '${_client}Hostname.1.Name': 'new.example.net',
      },
    ]);
    c.dispose();
  });

  test(
      'keeping the provider and the account keeps the stored password: it is '
      'not sent', () async {
    final c = await loaded(DdnsTestData.configuredResponse());
    final notifier = c.read(uspDdnsProvider.notifier);

    notifier.selectProvider(idOf(provider(c, 'No-IP')));
    notifier.updateSetting((s) => s.copyWith(hostname: 'other.example.net'));
    await notifier.save();

    expect(sets(), [
      {
        '${_client}Enable': true,
        '${_client}Server': 'Device.DynamicDNS.Server.2',
        '${_client}Interface': 'Device.IP.Interface.2',
        '${_client}Username': 'user@example.com',
        '${_client}Hostname.1.Enable': true,
        '${_client}Hostname.1.Name': 'other.example.net',
      },
    ]);
    c.dispose();
  });

  test('"Disabled" writes the client Enable alone', () async {
    final c = await loaded(DdnsTestData.configuredResponse());
    final notifier = c.read(uspDdnsProvider.notifier);

    notifier.selectProvider(null);
    await notifier.save();

    expect(sets(), [
      {'${_client}Enable': false},
    ]);
    c.dispose();
  });

  test('choosing a provider on a disabled client turns it on', () async {
    final c = await loaded(DdnsTestData.response());
    final notifier = c.read(uspDdnsProvider.notifier);

    notifier.selectProvider(idOf(provider(c, 'No-IP')));
    notifier.updateSetting((s) => s.copyWith(
        username: 'me@example.com',
        password: 'my-pass-123',
        hostname: 'me.example.net'));
    await notifier.save();

    expect(sets(), [
      {
        '${_client}Enable': true,
        '${_client}Server': 'Device.DynamicDNS.Server.2',
        '${_client}Interface': 'Device.IP.Interface.2',
        '${_client}Username': 'me@example.com',
        '${_client}Password': 'my-pass-123',
        '${_client}Hostname.1.Enable': true,
        '${_client}Hostname.1.Name': 'me.example.net',
      },
    ]);
    c.dispose();
  });

  test('the stored password may be kept only on the provider the router holds',
      () async {
    final c = await loaded(DdnsTestData.configuredResponse());
    final notifier = c.read(uspDdnsProvider.notifier);
    bool canKeep() =>
        c.read(uspDdnsProvider).settings.current.canKeepStoredPassword;

    expect(canKeep(), isTrue);
    notifier.selectProvider(idOf(provider(c, 'DynDNS')));
    expect(canKeep(), isFalse);
    notifier.selectProvider(idOf(provider(c, 'No-IP')));
    expect(canKeep(), isTrue);
    notifier.selectProvider(null);
    expect(canKeep(), isFalse);
    c.dispose();

    // An account stored with no provider: "Disabled" is not that provider.
    final none =
        await loaded(DdnsTestData.response(username: 'user@example.com'));
    expect(none.read(uspDdnsProvider).settings.current.canKeepStoredPassword,
        isFalse);
    none.dispose();
  });

  test('a provider with no name is keyed by its instance number', () async {
    final c = await loaded(
        DdnsTestData.response(servers: const [(true, ''), (true, 'No-IP')]));

    expect(
        c
            .read(uspDdnsProvider)
            .settings
            .current
            .providers
            .map((p) => p.identifierKey),
        ['1', 'no-ip']);
    c.dispose();
  });

  // #2169: what a refused save shows and logs. Written before the USP
  // failure types are replaced, and it needs no edit after.
  group('a save the router refuses', () {
    Future<UspDdnsNotifier> switching(WidgetTester tester) async {
      late ProviderContainer c;
      await tester.runAsync(
          () async => c = await loaded(DdnsTestData.configuredResponse()));
      addTearDown(c.dispose);
      final notifier = c.read(uspDdnsProvider.notifier);
      notifier.selectProvider(idOf(provider(c, 'DynDNS')));
      notifier.updateSetting((s) => s.copyWith(
          username: 'new@example.com',
          password: 'new-pass-123',
          hostname: 'new.example.net'));
      return notifier;
    }

    testWidgets('refused as a whole', (tester) async {
      final notifier = await switching(tester);
      answerSets(usp, setRefused('${_client}Server', code: 7004));

      final seen = await refusalOf(tester, notifier.save);

      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            'DDNS update failed: Device.DynamicDNS.Client.1.Server: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      final notifier = await switching(tester);
      answerSets(
          usp,
          setPartlyRefused('${_client}Hostname.1.Name',
              code: 7004, written: {'${_client}Server': 'x'}));

      final seen = await refusalOf(tester, notifier.save);

      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            '(Partial) DDNS update partial failure: Device.DynamicDNS.Client.1.Hostname.1.Name: Request denied',
      ));
    });
  });
}
