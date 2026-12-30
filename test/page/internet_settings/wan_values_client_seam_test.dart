import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/framework/preservable.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/components/usp_info_row.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_feature_state.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_settings.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_status.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_internet_settings_form.dart';
import 'package:privacy_gui/page/internet_settings/providers/usp_internet_settings_form_validator.dart';
import 'package:privacy_gui/page/internet_settings/providers/usp_internet_settings_notifier.dart';
import 'package:privacy_gui/page/internet_settings/services/usp_internet_settings_service.dart';
import 'package:privacy_gui/page/internet_settings/views/sections/usp_ipv4_section.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/provider_overrides/mock_internet_settings.dart';

class _MockUspClient extends Mock implements UspClient {}

final _theme = AppTheme.create(
  brightness: Brightness.light,
  seedColor: Colors.blue,
  designThemeBuilder: (c) => CustomDesignTheme.fromJson({'style': 'flat'}),
);

/// The router the Internet Settings page reads, for one WAN: what each GET of
/// the service's fetch is answered with (the shape of
/// `usp_internet_settings_service_test.dart`'s handler), and every write it
/// takes.
class _Router {
  _Router({
    this.addressingType = 'DHCP',
    this.enable = true,
    this.ppp = const {},
    this.mtu = '1500',
  });

  final String addressingType;
  final bool enable;

  /// `MaxMTUSize`. A PPP WAN takes at most 1492, so the PPP cases use 1400,
  /// for the form to be valid but for the connection mode.
  final String mtu;
  final Map<String, dynamic> ppp;
  final sets = <Map<String, dynamic>>[];

  Map<String, dynamic> _answer(List<String> paths) {
    bool asks(String s) => paths.any((p) => p.contains(s));
    if (asks('Ethernet.Link.*.Alias')) {
      return const {
        'Device.Ethernet.Link.1.Alias': 'eth-lan',
        'Device.Ethernet.Link.2.Alias': 'eth-wan',
      };
    }
    if (asks('IP.Interface.*.Alias')) {
      return const {
        'Device.IP.Interface.1.Alias': 'lan',
        'Device.IP.Interface.2.Alias': 'wan',
      };
    }
    if (asks('GRE.Tunnel')) {
      return const {'Device.GRE.Tunnel.1.RemoteEndpoints': 'pptp.example.com'};
    }
    if (asks('L2TPv2.Tunnel')) {
      return const {
        'Device.L2TPv2.Tunnel.1.RemoteEndpoints': 'l2tp.example.com'
      };
    }
    if (asks('DHCPv6.Client')) {
      return const {
        'Device.DHCPv6.Client.1.Enable': true,
        'Device.DHCPv6.Client.1.Interface': 'Device.IP.Interface.2',
        'Device.DHCPv6.Client.1.DUID': '00:01:00:01:2a:3b:4c:5d',
      };
    }
    if (asks('IPv6rd.InterfaceSetting')) {
      return const {
        'Device.IPv6rd.InterfaceSetting.1.Enable': false,
        'Device.IPv6rd.InterfaceSetting.1.SPIPv6Prefix': '',
        'Device.IPv6rd.InterfaceSetting.1.IPv4MaskLength': '0',
        'Device.IPv6rd.InterfaceSetting.1.BorderRelayIPv4Addresses': '',
      };
    }
    if (asks('AddressingType')) {
      return {
        'Device.IP.Interface.2.IPv4Address.1.AddressingType': addressingType,
        'Device.IP.Interface.2.MaxMTUSize': mtu,
        'Device.IP.Interface.2.LowerLayers': 'Device.Ethernet.Link.2',
        'Device.IP.Interface.2.X_LINKSYS_MTUMode': 'Manual',
        'Device.IP.Interface.2.IPv4Address.1.IPAddress': '192.168.1.100',
        'Device.IP.Interface.2.IPv4Address.1.SubnetMask': '255.255.255.0',
        'Device.IP.Interface.2.IPv4Address.1.X_LINKSYS_DefaultGateway':
            '192.168.1.1',
        'Device.IP.Interface.2.IPv4Address.1.X_LINKSYS_DNSServers':
            '8.8.8.8,8.8.4.4',
        'Device.IP.Interface.2.Enable': enable,
        'Device.Ethernet.Interface.1.MACAddress': '11:22:33:44:55:66',
      };
    }
    if (asks('IPv6Enable')) {
      return const {'Device.IP.Interface.2.IPv6Enable': true};
    }
    if (asks('PPP.Interface')) return ppp;
    if (asks('VLANTermination')) {
      return const {
        'Device.Ethernet.VLANTermination.1.Enable': false,
        'Device.Ethernet.VLANTermination.1.VLANID': '0',
      };
    }
    if (asks('DeviceInfo.HostName')) {
      return const {'Device.DeviceInfo.HostName': 'Community00080'};
    }
    return const {};
  }

  void stub(_MockUspClient usp) {
    when(() => usp.get(any())).thenAnswer(
        (inv) async => _answer(inv.positionalArguments[0] as List<String>));
    Future<Map<String, dynamic>> record(Invocation inv) async {
      sets.add(Map<String, dynamic>.from(inv.positionalArguments[0] as Map));
      return {
        'success': true,
        'result': {'data': <String, dynamic>{}},
      };
    }

    when(() => usp.set(any())).thenAnswer(record);
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer(record);
    when(() => usp.setOrdered(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer(record);
    // A save on a WAN with no PPP row creates one first.
    when(() => usp.add(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer((_) async => {
              'success': true,
              'result': {
                'data': {
                  'instances': ['Device.PPP.Interface.1.'],
                },
              },
            });
  }

  /// The PPP leaves of every write, in order.
  List<String> pppWrites() => [
        for (final s in sets)
          for (final e in s.entries)
            if (e.key.startsWith('Device.PPP.')) '${e.key}=${e.value}',
      ];
}

/// One PPP row, PPPoE unless [lowerLayers] names a tunnel.
Map<String, dynamic> _ppp({
  String trigger = 'AlwaysOn',
  String lowerLayers = '',
  String idleSeconds = '0',
}) =>
    {
      'Device.PPP.Interface.1.Username': 'testuser',
      'Device.PPP.Interface.1.Password': 'testpass',
      'Device.PPP.Interface.1.PPPoE.ServiceName': '',
      'Device.PPP.Interface.1.ConnectionTrigger': trigger,
      'Device.PPP.Interface.1.IdleDisconnectTime': idleSeconds,
      'Device.PPP.Interface.1.LCPEcho': '30',
      'Device.PPP.Interface.1.LCPEchoRetry': '5',
      'Device.PPP.Interface.1.ConnectionStatus': 'Connected',
      'Device.PPP.Interface.1.LowerLayers': lowerLayers,
    };

class _Editable extends FixedInternetSettingsNotifier {
  _Editable(super.initialState);

  @override
  void updateField(
      UspInternetSettingsForm Function(UspInternetSettingsForm) updater) {
    state = state.copyWith(
      settings: state.settings
          .update(InternetSettingsSettings(form: updater(state.edited))),
    );
  }
}

InternetSettingsFeatureState _stateOf(InternetSettingsFetchResult r,
        {required bool editing}) =>
    InternetSettingsFeatureState(
      settings: Preservable(
        original: InternetSettingsSettings(form: r.form),
        current: InternetSettingsSettings(form: r.form),
      ),
      status: InternetSettingsStatus(
        isLoading: false,
        isEditing: editing,
        readOnlyInfo: r.readOnlyInfo,
        pppRowId: r.pppRowId,
        vlanRowId: r.vlanRowId,
      ),
    );

/// The WAN's connection type and PPP connection mode as the Internet Settings
/// page reads them from the router, through the real service over a mocked
/// [UspClient] (#2189). Pinned on `e95d8873b` before those TR-181 values move
/// out of the page models, the form and the section.
void main() {
  late _MockUspClient usp;
  late AppLocalizations l;

  setUpAll(() async {
    registerFallbackValue(<String>[]);
    registerFallbackValue(<String, dynamic>{});
    l = await AppLocalizations.delegate.load(const Locale('en'));
  });

  setUp(() => usp = _MockUspClient());

  Future<InternetSettingsFetchResult> fetch(_Router router) {
    router.stub(usp);
    return UspInternetSettingsService(usp).fetchSettings();
  }

  group('the connection type', () {
    for (final (addressing, enable, lower) in _typeCases) {
      test(
          'AddressingType "$addressing", Enable $enable, PPP LowerLayers '
          '"$lower"', () async {
        final r = await fetch(_Router(
          addressingType: addressing,
          enable: enable,
          ppp: _ppp(lowerLayers: lower),
        ));

        expect(
            r.form.connectionType.name, _types['$addressing $enable $lower']);
      });
    }
  });

  group('the PPP connection mode', () {
    Widget host(Widget child) => MaterialApp(
          theme: _theme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SingleChildScrollView(child: child)),
        );

    /// Whether each radio of the connection mode is selected, in order.
    List<bool> radios(WidgetTester tester) => [
          for (final w in tester.widgetList(find.byWidgetPredicate(
              (w) => w.runtimeType.toString().startsWith('AppRadio<'))))
            (w as dynamic).value == (w as dynamic).groupValue,
        ];

    bool shown(String label) => find.text(label).evaluate().isNotEmpty;

    for (final (name, ppp) in _modeCases) {
      testWidgets('$name: what the page shows and validates', (tester) async {
        final r = await tester.runAsync(() => fetch(_Router(
              addressingType: 'IPCP',
              ppp: ppp,
              mtu: '1400',
            )));

        await tester.pumpWidget(ProviderScope(
          child: host(UspIpv4Section(
              state: _stateOf(r!, editing: false), isEditing: false)),
        ));
        await tester.pumpAndSettle();
        final row = tester.widget<UspInfoRow>(find.byWidgetPredicate(
            (w) => w is UspInfoRow && w.label == l.connectionMode));

        await tester.pumpWidget(ProviderScope(
          child: host(UspIpv4Section(
              state: _stateOf(r, editing: true), isEditing: true)),
        ));
        await tester.pumpAndSettle();

        expect([
          'row "${row.value}"',
          'radios ${radios(tester)}',
          'idle ${shown(l.maxIdleTime)}',
          'keepAlive ${shown(l.lcpEchoInterval)}',
          'valid ${validateForm(r.form)}',
        ], _modes['$name shows']);
      });

      testWidgets('$name: what a save writes, unchanged and switched',
          (tester) async {
        final router = _Router(addressingType: 'IPCP', ppp: ppp, mtu: '1400');
        final r = await tester.runAsync(() => fetch(router));
        final container = ProviderContainer(overrides: [
          uspInternetSettingsProvider
              .overrideWith(() => _Editable(_stateOf(r!, editing: true))),
        ]);
        addTearDown(container.dispose);
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: host(Consumer(
            builder: (context, ref, _) => UspIpv4Section(
                state: ref.watch(uspInternetSettingsProvider), isEditing: true),
          )),
        ));
        await tester.pumpAndSettle();

        final svc = UspInternetSettingsService(usp);
        await tester
            .runAsync(() => svc.saveAll(r!.form, r.form, pppRow: r.pppRowId));
        final unchanged = router.pppWrites();
        router.sets.clear();

        // Pick the radio that is not selected (the second when neither is).
        final picked = radios(tester).first ? l.connectOnDemand : l.keepAlive;
        final other = radios(tester).any((s) => s) ? picked : l.connectOnDemand;
        await tester.tap(find.text(other));
        await tester.pumpAndSettle();
        final s = container.read(uspInternetSettingsProvider).settings;
        await tester.runAsync(() =>
            svc.saveAll(s.original.form, s.current.form, pppRow: r!.pppRowId));

        expect([
          'unchanged $unchanged',
          'picked "$other"',
          'switched ${router.pppWrites()}',
          'valid after ${validateForm(s.current.form)}',
        ], _modes['$name saves']);
      });
    }
  });
}

/// AddressingType, Enable and the PPP row's LowerLayers.
const _typeCases = [
  ('DHCP', true, ''),
  ('Static', true, ''),
  ('IPCP', true, ''),
  ('IPCP', true, 'Device.GRE.Tunnel.1.Interface.1'),
  ('IPCP', true, 'Device.L2TPv2.Tunnel.1.Interface.1'),
  ('IPCP', true, 'Device.Ethernet.Link.2'),
  ('IPCP', true, 'Device.gre.Tunnel.1.Interface.1'),
  ('DHCP', false, ''),
  ('Static', false, ''),
  ('IPCP', false, 'Device.GRE.Tunnel.1.Interface.1'),
  ('', true, ''),
  ('dhcp', true, ''),
  ('static', true, ''),
  ('ipcp', true, ''),
  ('AutoIP', true, ''),
];

/// Each ConnectionTrigger the router may report, and no PPP row at all.
final _modeCases = [
  ('AlwaysOn', _ppp(trigger: 'AlwaysOn')),
  ('OnDemand', _ppp(trigger: 'OnDemand', idleSeconds: '300')),
  ('Manual', _ppp(trigger: 'Manual')),
  ('an empty ConnectionTrigger', _ppp(trigger: '')),
  ('ondemand in lower case', _ppp(trigger: 'ondemand', idleSeconds: '300')),
  ('no PPP row', const <String, dynamic>{}),
];

// Read from a run on the base (e95d8873b). A case missing here fails.
//
// One deliberate change since (#2189): the read-only Connection Mode row names
// the mode with its radio's words, where it printed the router's
// ConnectionTrigger; a value the page does not offer is blank. The five `row`
// lines below that changed were "AlwaysOn", "OnDemand", "Manual", "ondemand"
// and "AlwaysOn" (no PPP row).
const _types = <String, String>{
  'DHCP true ': 'dhcp',
  'Static true ': 'staticIp',
  'IPCP true ': 'pppoe',
  'IPCP true Device.GRE.Tunnel.1.Interface.1': 'pptp',
  'IPCP true Device.L2TPv2.Tunnel.1.Interface.1': 'l2tp',
  'IPCP true Device.Ethernet.Link.2': 'pppoe',
  'IPCP true Device.gre.Tunnel.1.Interface.1': 'pppoe',
  'DHCP false ': 'bridge',
  'Static false ': 'bridge',
  'IPCP false Device.GRE.Tunnel.1.Interface.1': 'bridge',
  ' true ': 'dhcp',
  'dhcp true ': 'dhcp',
  'static true ': 'dhcp',
  'ipcp true ': 'dhcp',
  'AutoIP true ': 'dhcp',
};
const _modes = <String, List<String>>{
  'AlwaysOn shows': [
    'row "Keep alive"',
    'radios [true, false]',
    'idle false',
    'keepAlive true',
    'valid true',
  ],
  'AlwaysOn saves': [
    'unchanged [Device.PPP.Interface.1.LCPEcho=30, Device.PPP.Interface.1.LCPEchoRetry=5, Device.PPP.Interface.1.LCPEchoAdaptive=false]',
    'picked "Connect on demand"',
    'switched [Device.PPP.Interface.1.ConnectionTrigger=OnDemand, Device.PPP.Interface.1.IdleDisconnectTime=0]',
    'valid after false',
  ],
  'OnDemand shows': [
    'row "Connect on demand"',
    'radios [false, true]',
    'idle true',
    'keepAlive false',
    'valid true',
  ],
  'OnDemand saves': [
    'unchanged []',
    'picked "Keep alive"',
    'switched [Device.PPP.Interface.1.ConnectionTrigger=AlwaysOn, Device.PPP.Interface.1.LCPEcho=30, Device.PPP.Interface.1.LCPEchoRetry=5, Device.PPP.Interface.1.LCPEchoAdaptive=false]',
    'valid after true',
  ],
  'Manual shows': [
    'row ""',
    'radios [false, false]',
    'idle false',
    'keepAlive true',
    'valid true',
  ],
  'Manual saves': [
    'unchanged [Device.PPP.Interface.1.LCPEcho=30, Device.PPP.Interface.1.LCPEchoRetry=5, Device.PPP.Interface.1.LCPEchoAdaptive=false]',
    'picked "Connect on demand"',
    'switched [Device.PPP.Interface.1.ConnectionTrigger=OnDemand, Device.PPP.Interface.1.IdleDisconnectTime=0]',
    'valid after false',
  ],
  'an empty ConnectionTrigger shows': [
    'row ""',
    'radios [false, false]',
    'idle false',
    'keepAlive true',
    'valid true',
  ],
  'an empty ConnectionTrigger saves': [
    'unchanged [Device.PPP.Interface.1.LCPEcho=30, Device.PPP.Interface.1.LCPEchoRetry=5, Device.PPP.Interface.1.LCPEchoAdaptive=false]',
    'picked "Connect on demand"',
    'switched [Device.PPP.Interface.1.ConnectionTrigger=OnDemand, Device.PPP.Interface.1.IdleDisconnectTime=0]',
    'valid after false',
  ],
  'ondemand in lower case shows': [
    'row ""',
    'radios [false, false]',
    'idle false',
    'keepAlive true',
    'valid true',
  ],
  'ondemand in lower case saves': [
    'unchanged [Device.PPP.Interface.1.LCPEcho=30, Device.PPP.Interface.1.LCPEchoRetry=5, Device.PPP.Interface.1.LCPEchoAdaptive=false]',
    'picked "Connect on demand"',
    'switched [Device.PPP.Interface.1.ConnectionTrigger=OnDemand, Device.PPP.Interface.1.IdleDisconnectTime=300]',
    'valid after true',
  ],
  'no PPP row shows': [
    'row "Keep alive"',
    'radios [true, false]',
    'idle false',
    'keepAlive true',
    'valid false',
  ],
  'no PPP row saves': [
    'unchanged [Device.PPP.Interface.1.LCPEcho=30, Device.PPP.Interface.1.LCPEchoRetry=5, Device.PPP.Interface.1.LCPEchoAdaptive=false]',
    'picked "Connect on demand"',
    'switched [Device.PPP.Interface.1.ConnectionTrigger=OnDemand, Device.PPP.Interface.1.IdleDisconnectTime=0]',
    'valid after false',
  ],
};
