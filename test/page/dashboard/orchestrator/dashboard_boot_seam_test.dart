// #2171 — characterization of the dashboard's boot, as the orchestrator runs
// it, before the orchestrator stops reaching into the USP layer.
//
// THE DECISION GUARDED. #2171 moves the orchestrator onto the #2167 facades:
// the session check and restore, the wait for the bridge to go idle, the push
// channel's connect and core subscriptions, and the WAN-path retry. What the
// dashboard does at boot must not change while that moves:
//
//   - what is read, in what order, and when the dashboard counts as ready;
//   - when the session is restored, and what a refused restore leaves;
//   - when the push channel connects and which core subscriptions it
//     registers, only once the first reads have settled and the bridge is idle;
//   - what a pull to refresh, a later local login, a new client and the
//     backoff retry each read again.
//
// WHY THIS TEST TYPE. The orchestrator runs for real, with the real domain-ready
// signal and backoff retry. Below it, the USP layer's own providers are mocks
// that write what is asked of them to one log: the client (whether the session
// is authenticated), the auth coordinator (the restore), the request throttler
// (the wait for idle) and the SSE manager. The #2167 facades are built on those
// same providers, so the log reads the same whichever the orchestrator calls.
// The domain providers, which this ticket does not touch, are fakes that log
// their read and fail it, as a bridge still starting up does; system info
// answers, since the monitor's first snapshot is made from it.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/usp/providers/bridge_request_throttler_provider.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/providers/wan_interface_path_provider.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/session_restore_outcome.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/models/system_monitor_state.dart';
import 'package:privacy_gui/page/_shared/providers/usp_system_monitor_notifier.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/admin/providers/time_data_provider.dart';
import 'package:privacy_gui/page/administration/providers/upnp_data_provider.dart';
import 'package:privacy_gui/page/dashboard/models/package_widget_template.dart';
import 'package:privacy_gui/page/dashboard/orchestrator/dashboard_orchestrator.dart';
import 'package:privacy_gui/page/dashboard/providers/package_widget_loader.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/firewall/providers/firewall_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_auto_update_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_banks_data_provider.dart';
import 'package:privacy_gui/page/internet_settings/providers/wan_data_provider.dart';
import 'package:privacy_gui/page/ipv6_port_service/providers/ipv6_port_service_data_provider.dart';
import 'package:privacy_gui/page/local_network/providers/dhcp_data_provider.dart';
import 'package:privacy_gui/page/local_network/providers/ethernet_data_provider.dart';
import 'package:privacy_gui/page/local_network/providers/lan_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/port_forwarding/providers/port_forwarding_data_provider.dart';
import 'package:privacy_gui/page/port_forwarding/providers/port_triggering_data_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';
import 'package:privacy_gui/providers/auth/auth_provider.dart';

import '../../../core/usp/mocks.dart';
import '../../../mocks/test_data/system_info_test_data.dart';

class _MockAuthCoordinator extends Mock implements UspAuthCoordinator {}

class _MockThrottler extends Mock implements BridgeRequestThrottler {}

/// One boot's world: what everything was asked, in order, and how the USP
/// layer answers.
class _Boot {
  final log = <String>[];

  /// Whether the client holds an authenticated session.
  bool authenticated = true;

  /// Whether a restore brings the session back.
  bool restores = true;

  /// Whether the push channel is already connected.
  bool connected = false;

  LoginType loginType = LoginType.local;

  /// Domain reads the test holds open until it lets them go.
  final held = <String, Completer<void>>{};

  /// The wait for the bridge to go idle, when the test holds it.
  Completer<void>? idle;

  /// Logs a domain read, waits while it is held, then fails it, as a bridge
  /// still starting up does, unless [value] answers it.
  Future<T> read<T>(String name, [T Function()? value]) async {
    log.add('read $name');
    final hold = held[name];
    if (hold != null) await hold.future;
    if (value == null) throw StateError('$name unavailable');
    return value();
  }
}

late _Boot _boot;

class _SystemInfo extends SystemInfoDataNotifier {
  @override
  Future<SystemInfoData> build() => _boot.read(
      'systemInfo', () => SystemInfoData(model: SystemInfoTestData.create()));
}

class _Devices extends DevicesDataNotifier {
  @override
  Future<DevicesData> build() => _boot.read('devices');
}

class _Ethernet extends EthernetDataNotifier {
  @override
  Future<EthernetData> build() => _boot.read('ethernet');
}

class _Wifi extends WifiDataNotifier {
  @override
  Future<WifiData> build() => _boot.read('wifi');
}

class _Wan extends WanDataNotifier {
  @override
  Future<WanData> build() => _boot.read('wan');
}

class _Lan extends LanDataNotifier {
  @override
  Future<LanData> build() => _boot.read('lan');
}

class _Dhcp extends DhcpDataNotifier {
  @override
  Future<DhcpData> build() => _boot.read('dhcp');
}

class _Firewall extends FirewallDataNotifier {
  @override
  Future<FirewallData> build() => _boot.read('firewall');
}

class _PortForwarding extends PortForwardingDataNotifier {
  @override
  Future<PortForwardingData> build() => _boot.read('portForwarding');
}

class _PortTriggering extends PortTriggeringDataNotifier {
  @override
  Future<PortTriggeringData> build() => _boot.read('portTriggering');
}

class _Time extends TimeDataNotifier {
  @override
  Future<TimeData> build() => _boot.read('time');
}

class _FirmwareBanks extends FirmwareBanksDataNotifier {
  @override
  Future<FirmwareBanksData> build() => _boot.read('firmwareBanks');
}

class _FirmwareAutoUpdate extends FirmwareAutoUpdateDataNotifier {
  @override
  Future<FirmwareAutoUpdateUIModel> build() => _boot.read('firmwareAutoUpdate');
}

class _MacFilter extends MacFilterDataNotifier {
  @override
  Future<MacFilterData> build() => _boot.read('macFilter');
}

class _PackageWidgets extends PackageWidgetLoader {
  @override
  Future<Map<String, PackageWidgetTemplate>> build() =>
      _boot.read('packageWidgets', () => const {});
}

class _Monitor extends UspSystemMonitorNotifier {
  @override
  SystemMonitorState build() => const SystemMonitorState();

  @override
  void pushSnapshot(SystemSnapshot snapshot) =>
      _boot.log.add('monitor snapshot, uptime ${snapshot.uptimeSeconds}');
}

class _Auth extends AuthNotifier {
  @override
  Future<AuthState> build() async => AuthState(loginType: _boot.loginType);

  void become(LoginType loginType) =>
      state = AsyncData(AuthState(loginType: loginType));
}

class _Connection extends AppConnectionStateNotifier {
  @override
  AppConnectionState build() => AppConnectionState.authenticated;
}

/// The client the app holds; a test swaps it to give the session a new one.
final _client = StateProvider<UspClient?>((ref) => null);

String _orchestrator(AsyncValue<DashboardOrchestratorState> s) => switch (s) {
      AsyncError(:final error) => 'orchestrator: failed, ${error.runtimeType}',
      AsyncData(:final value) when !s.isLoading =>
        'orchestrator: ready, authenticated ${value.isAuthenticated}',
      _ => 'orchestrator: loading',
    };

void main() {
  late MockUspClient usp;
  late _MockAuthCoordinator auth;
  late _MockThrottler throttler;
  late MockSseManager sse;

  setUp(() {
    _boot = _Boot();
    usp = MockUspClient();
    auth = _MockAuthCoordinator();
    throttler = _MockThrottler();
    sse = MockSseManager();
    when(() => usp.isAuthenticated).thenAnswer((_) => _boot.authenticated);
    when(() => auth.restoreSession()).thenAnswer((_) async {
      _boot.log.add('restore session');
      if (_boot.restores) _boot.authenticated = true;
      return _boot.restores
          ? SessionRestoreOutcome.restored
          : SessionRestoreOutcome.rejected;
    });
    when(() => throttler.whenIdle()).thenAnswer((_) async {
      _boot.log.add('wait for idle');
      await _boot.idle?.future;
    });
    when(() => sse.isConnected).thenAnswer((_) {
      _boot.log.add('connected? ${_boot.connected}');
      return _boot.connected;
    });
    when(() => sse.connect()).thenAnswer((_) async {
      _boot.log.add('connect');
      _boot.connected = true;
    });
    when(() => sse.setCoreSubscriptions(any())).thenAnswer((inv) {
      final rows =
          inv.positionalArguments.first as List<(String, String, String)>;
      _boot.log.add('core subscriptions: ${rows.map((r) => r.$1).join(', ')}');
    });
    when(() => sse.registerCoreSubscriptions()).thenAnswer((_) async {
      _boot.log.add('register core subscriptions');
    });
  });

  setUpAll(() => registerFallbackValue(<(String, String, String)>[]));

  List<Override> overrides({
    bool withClient = true,
    bool withSse = true,
    DeviceCapabilities capabilities = DeviceCapabilities.empty,
  }) =>
      [
        _client.overrideWith((ref) => withClient ? usp : null),
        uspClientProvider.overrideWith((ref) => ref.watch(_client)),
        uspAuthCoordinatorProvider.overrideWithValue(auth),
        bridgeRequestThrottlerProvider.overrideWithValue(throttler),
        sseManagerProvider.overrideWithValue(withSse ? sse : null),
        deviceCapabilitiesProvider.overrideWithValue(capabilities),
        authProvider.overrideWith(_Auth.new),
        appConnectionStateProvider.overrideWith(_Connection.new),
        wanInterfacePathProvider.overrideWith((ref) async {
          _boot.log.add('resolve WAN path');
          return null;
        }),
        systemInfoDataProvider.overrideWith(_SystemInfo.new),
        devicesDataProvider.overrideWith(_Devices.new),
        ethernetDataProvider.overrideWith(_Ethernet.new),
        wifiDataProvider.overrideWith(_Wifi.new),
        wanDataProvider.overrideWith(_Wan.new),
        lanDataProvider.overrideWith(_Lan.new),
        dhcpDataProvider.overrideWith(_Dhcp.new),
        firewallDataProvider.overrideWith(_Firewall.new),
        portForwardingDataProvider.overrideWith(_PortForwarding.new),
        portTriggeringDataProvider.overrideWith(_PortTriggering.new),
        timeDataProvider.overrideWith(_Time.new),
        firmwareBanksDataProvider.overrideWith(_FirmwareBanks.new),
        firmwareAutoUpdateDataProvider.overrideWith(_FirmwareAutoUpdate.new),
        macFilterDataProvider.overrideWith(_MacFilter.new),
        upnpDataProvider.overrideWith((ref) => _boot.read<bool>('upnp')),
        ipv6PortServiceDataProvider
            .overrideWith((ref) => _boot.read('ipv6PortService')),
        packageWidgetLoaderProvider.overrideWith(_PackageWidgets.new),
        uspSystemMonitorProvider.overrideWith(_Monitor.new),
      ];

  /// Opens the dashboard: the login has settled, then the orchestrator runs.
  Future<ProviderContainer> boot({
    bool withClient = true,
    bool withSse = true,
    DeviceCapabilities capabilities = DeviceCapabilities.empty,
  }) async {
    final c = ProviderContainer(
      overrides: overrides(
          withClient: withClient, withSse: withSse, capabilities: capabilities),
    );
    addTearDown(c.dispose);
    await c.read(authProvider.future);
    c.listen(dashboardOrchestratorProvider,
        (_, next) => _boot.log.add(_orchestrator(next)),
        fireImmediately: true);
    await settle();
    return c;
  }

  group('boot', () {
    test(
        'a session already open reads, settles, then connects the push '
        'channel', () async {
      await boot();
      expect(_boot.log, [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read wifi',
        'read wan',
        'read lan',
        'read dhcp',
        'read firewall',
        'read portForwarding',
        'read portTriggering',
        'read time',
        'read firmwareBanks',
        'read firmwareAutoUpdate',
        'read macFilter',
        'read upnp',
        'read ipv6PortService',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read packageWidgets',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
        'connected? false',
        'connect',
        'core subscriptions: mesh-nodes-objectcreation, mesh-nodes-objectdeletion, ethernet-valuechange, wan-status-valuechange, dhcp-clients-02, ddns-valuechange, wifi-clients-01, connected-devices-objectcreation, connected-devices-objectdeletion, connected-devices-valuechange',
        'register core subscriptions',
      ]);
    });

    test('with the MAC filter, its push is among the core subscriptions',
        () async {
      await boot(
          capabilities:
              DeviceCapabilities(const {DeviceCapability.wifiMacFilter}));
      expect(_boot.log, [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read wifi',
        'read wan',
        'read lan',
        'read dhcp',
        'read firewall',
        'read portForwarding',
        'read portTriggering',
        'read time',
        'read firmwareBanks',
        'read firmwareAutoUpdate',
        'read macFilter',
        'read upnp',
        'read ipv6PortService',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read packageWidgets',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
        'connected? false',
        'connect',
        'core subscriptions: mesh-nodes-objectcreation, mesh-nodes-objectdeletion, mac-filter-mode-valuechange, ethernet-valuechange, wan-status-valuechange, dhcp-clients-02, ddns-valuechange, wifi-clients-01, connected-devices-objectcreation, connected-devices-objectdeletion, connected-devices-valuechange',
        'register core subscriptions',
      ]);
    });

    test('a push channel already connected is not connected again', () async {
      _boot.connected = true;
      await boot();
      expect(_boot.log, [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read wifi',
        'read wan',
        'read lan',
        'read dhcp',
        'read firewall',
        'read portForwarding',
        'read portTriggering',
        'read time',
        'read firmwareBanks',
        'read firmwareAutoUpdate',
        'read macFilter',
        'read upnp',
        'read ipv6PortService',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read packageWidgets',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
        'connected? true',
        'core subscriptions: mesh-nodes-objectcreation, mesh-nodes-objectdeletion, ethernet-valuechange, wan-status-valuechange, dhcp-clients-02, ddns-valuechange, wifi-clients-01, connected-devices-objectcreation, connected-devices-objectdeletion, connected-devices-valuechange',
        'register core subscriptions',
      ]);
    });

    test('with no push channel, nothing is registered', () async {
      await boot(withSse: false);
      expect(_boot.log, [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read wifi',
        'read wan',
        'read lan',
        'read dhcp',
        'read firewall',
        'read portForwarding',
        'read portTriggering',
        'read time',
        'read firmwareBanks',
        'read firmwareAutoUpdate',
        'read macFilter',
        'read upnp',
        'read ipv6PortService',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read packageWidgets',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
      ]);
    });

    test('the push channel waits for the first reads, then for the bridge',
        () async {
      for (final name in ['systemInfo', 'devices', 'ethernet']) {
        _boot.held[name] = Completer();
      }
      _boot.idle = Completer();
      await boot();
      expect(List.of(_boot.log), [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read wifi',
        'read wan',
        'read lan',
        'read dhcp',
        'read firewall',
        'read portForwarding',
        'read portTriggering',
        'read time',
        'read firmwareBanks',
        'read firmwareAutoUpdate',
        'read macFilter',
        'read upnp',
        'read ipv6PortService',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read packageWidgets',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
      ]);
      for (final name in ['ethernet', 'systemInfo']) {
        _boot.held[name]!.complete();
        await settle();
      }
      expect(List.of(_boot.log), [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read wifi',
        'read wan',
        'read lan',
        'read dhcp',
        'read firewall',
        'read portForwarding',
        'read portTriggering',
        'read time',
        'read firmwareBanks',
        'read firmwareAutoUpdate',
        'read macFilter',
        'read upnp',
        'read ipv6PortService',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read packageWidgets',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
      ]);
      _boot.held['devices']!.complete();
      await settle();
      expect(List.of(_boot.log), [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read wifi',
        'read wan',
        'read lan',
        'read dhcp',
        'read firewall',
        'read portForwarding',
        'read portTriggering',
        'read time',
        'read firmwareBanks',
        'read firmwareAutoUpdate',
        'read macFilter',
        'read upnp',
        'read ipv6PortService',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read packageWidgets',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
      ]);
      _boot.idle!.complete();
      await settle();
      expect(_boot.log, [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read wifi',
        'read wan',
        'read lan',
        'read dhcp',
        'read firewall',
        'read portForwarding',
        'read portTriggering',
        'read time',
        'read firmwareBanks',
        'read firmwareAutoUpdate',
        'read macFilter',
        'read upnp',
        'read ipv6PortService',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read packageWidgets',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
        'connected? false',
        'connect',
        'core subscriptions: mesh-nodes-objectcreation, mesh-nodes-objectdeletion, ethernet-valuechange, wan-status-valuechange, dhcp-clients-02, ddns-valuechange, wifi-clients-01, connected-devices-objectcreation, connected-devices-objectdeletion, connected-devices-valuechange',
        'register core subscriptions',
      ]);
    });
  });

  group('the session', () {
    test('a closed one is restored first, then the boot goes on', () async {
      _boot.authenticated = false;
      await boot();
      expect(_boot.log, [
        'restore session',
        'orchestrator: loading',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read wifi',
        'read wan',
        'read lan',
        'read dhcp',
        'read firewall',
        'read portForwarding',
        'read portTriggering',
        'read time',
        'read firmwareBanks',
        'read firmwareAutoUpdate',
        'read macFilter',
        'read upnp',
        'read ipv6PortService',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read packageWidgets',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
        'connected? false',
        'connect',
        'core subscriptions: mesh-nodes-objectcreation, mesh-nodes-objectdeletion, ethernet-valuechange, wan-status-valuechange, dhcp-clients-02, ddns-valuechange, wifi-clients-01, connected-devices-objectcreation, connected-devices-objectdeletion, connected-devices-valuechange',
        'register core subscriptions',
      ]);
    });

    test('a restore the router refuses stops the boot', () async {
      _boot.authenticated = false;
      _boot.restores = false;
      await boot();
      expect(_boot.log, [
        'restore session',
        'orchestrator: loading',
        'orchestrator: failed, NotAuthenticatedError',
      ]);
    });

    test('Remote Assistance is not restored, and counts as authenticated',
        () async {
      _boot.authenticated = false;
      _boot.loginType = LoginType.remote;
      await boot();
      expect(_boot.log, [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read wifi',
        'read wan',
        'read lan',
        'read dhcp',
        'read firewall',
        'read portForwarding',
        'read portTriggering',
        'read time',
        'read firmwareBanks',
        'read firmwareAutoUpdate',
        'read macFilter',
        'read upnp',
        'read ipv6PortService',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'read packageWidgets',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
        'connected? false',
        'connect',
        'core subscriptions: mesh-nodes-objectcreation, mesh-nodes-objectdeletion, ethernet-valuechange, wan-status-valuechange, dhcp-clients-02, ddns-valuechange, wifi-clients-01, connected-devices-objectcreation, connected-devices-objectdeletion, connected-devices-valuechange',
        'register core subscriptions',
      ]);
    });

    test('with no client, the boot stops before anything is read', () async {
      await boot(withClient: false);
      expect(_boot.log, [
        'orchestrator: loading',
        'orchestrator: failed, ServiceNotInitializedError',
      ]);
    });
  });

  group('reading again', () {
    test('a pull to refresh re-reads, retries the WAN path, and boots again',
        () async {
      final c = await boot();
      _boot.log.clear();
      await c.read(dashboardOrchestratorProvider.notifier).refreshAll();
      await settle();
      expect(_boot.log, [
        'resolve WAN path',
        'read systemInfo',
        'read devices',
        'read ethernet',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
        'connected? true',
        'core subscriptions: mesh-nodes-objectcreation, mesh-nodes-objectdeletion, ethernet-valuechange, wan-status-valuechange, dhcp-clients-02, ddns-valuechange, wifi-clients-01, connected-devices-objectcreation, connected-devices-objectdeletion, connected-devices-valuechange',
        'register core subscriptions',
      ]);
    });

    test('a local login after another kind boots again', () async {
      _boot.loginType = LoginType.remote;
      final c = await boot();
      _boot.log.clear();
      (c.read(authProvider.notifier) as _Auth).become(LoginType.local);
      await settle();
      expect(_boot.log, [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
        'connected? true',
        'core subscriptions: mesh-nodes-objectcreation, mesh-nodes-objectdeletion, ethernet-valuechange, wan-status-valuechange, dhcp-clients-02, ddns-valuechange, wifi-clients-01, connected-devices-objectcreation, connected-devices-objectdeletion, connected-devices-valuechange',
        'register core subscriptions',
      ]);
    });

    test('a new client boots again', () async {
      final c = await boot();
      _boot.log.clear();
      final next = MockUspClient();
      when(() => next.isAuthenticated).thenReturn(true);
      c.read(_client.notifier).state = next;
      await settle();
      expect(_boot.log, [
        'read systemInfo',
        'read devices',
        'read ethernet',
        'orchestrator: loading',
        'orchestrator: ready, authenticated true',
        'monitor snapshot, uptime 3600',
        'wait for idle',
        'connected? true',
        'core subscriptions: mesh-nodes-objectcreation, mesh-nodes-objectdeletion, ethernet-valuechange, wan-status-valuechange, dhcp-clients-02, ddns-valuechange, wifi-clients-01, connected-devices-objectcreation, connected-devices-objectdeletion, connected-devices-valuechange',
        'register core subscriptions',
      ]);
    });

    test('failed reads are retried at 5, 10 and 20 seconds', () {
      fakeAsync((async) {
        final c = ProviderContainer(overrides: overrides());
        c.read(authProvider);
        async.flushMicrotasks();
        c.listen(dashboardOrchestratorProvider,
            (_, next) => _boot.log.add(_orchestrator(next)),
            fireImmediately: true);
        async.flushMicrotasks();
        final atBoot = _boot.log.length;
        // The retries are 5, 10 and 20 seconds apart: at 5 s, 15 s and 35 s.
        var at = 0;
        for (final seconds in [5, 10, 20, 40]) {
          async.elapse(Duration(seconds: seconds));
          at += seconds;
          _boot.log.add('-- ${at}s after boot');
        }
        expect(_boot.log.sublist(atBoot), [
          'read wifi',
          'read wan',
          'read lan',
          'read dhcp',
          'read firewall',
          'read portForwarding',
          'read portTriggering',
          'read time',
          'read firmwareBanks',
          'read firmwareAutoUpdate',
          'read macFilter',
          'read upnp',
          'read ipv6PortService',
          '-- 5s after boot',
          'read devices',
          'read ethernet',
          '-- 15s after boot',
          'read devices',
          'read ethernet',
          'read wifi',
          'read wan',
          'read lan',
          'read dhcp',
          'read firewall',
          'read portForwarding',
          'read portTriggering',
          'read time',
          'read firmwareBanks',
          'read firmwareAutoUpdate',
          'read macFilter',
          'read upnp',
          'read ipv6PortService',
          '-- 35s after boot',
          '-- 75s after boot',
        ]);
        c.dispose();
      });
    });
  });
}

Future<void> settle() async {
  for (var i = 0; i < 5; i++) {
    await pumpEventQueue();
  }
}
