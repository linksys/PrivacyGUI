import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/models/sse_notification.dart';
import 'package:privacy_gui/core/usp/providers/sse_invalidation_provider.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/providers/wan_interface_path_provider.dart';
import 'package:privacy_gui/generated/subscriptions.g.dart';

import '../mocks.dart';

void main() {
  late MockSseManager mockManager;
  late SseNotificationHandler capturedHandler;

  /// Sets up a [ProviderContainer] that overrides [sseManagerProvider] with
  /// [mockManager] and captures the wildcard handler callback.
  ///
  /// [wanPath] overrides the resolved WAN interface path so tests can exercise
  /// WAN-status classification without a live `Alias` lookup; null is a WAN
  /// that has not resolved. Defaults to `Device.IP.Interface.5.`.
  ProviderContainer createContainer({
    String? wanPath = 'Device.IP.Interface.5.',
  }) {
    when(() => mockManager.addWildcardHandler(any())).thenAnswer((invocation) {
      capturedHandler =
          invocation.positionalArguments[0] as SseNotificationHandler;
      return () {}; // cleanup function
    });

    final container = ProviderContainer(
      overrides: [
        sseManagerProvider.overrideWithValue(mockManager),
        wanInterfacePathProvider.overrideWith((ref) async => wanPath),
      ],
    );
    // Force the provider to build
    container.listen(sseInvalidationProvider, (_, __) {});
    return container;
  }

  /// Helper: builds a notification with the given type and path payload.
  SseNotification notification({
    required String type,
    String? paramPath,
    String? objPath,
  }) {
    final payload = <String, dynamic>{
      'subscription_id': 'cpe-1',
      'type': type,
    };
    if (type == 'ValueChange' && paramPath != null) {
      payload['value_change'] = {'param_path': paramPath};
    }
    if (type == 'ObjectCreation' && objPath != null) {
      payload['obj_creation'] = {'obj_path': objPath};
    }
    if (type == 'ObjectDeletion' && objPath != null) {
      payload['obj_deletion'] = {'obj_path': objPath};
    }
    return SseNotification(
      subscriptionId: 'cpe-1',
      type: type,
      payload: payload,
    );
  }

  setUp(() {
    mockManager = MockSseManager();
  });

  // ---------------------------------------------------------------------------
  // _extractPath (tested indirectly via provider)
  // ---------------------------------------------------------------------------
  group('_extractPath', () {
    test('ValueChange → value_change.param_path', () async {
      final container = createContainer();
      final domains = <InvalidationDomain>[];
      container.listen(sseInvalidationProvider, (_, next) {
        if (next.hasValue) domains.add(next.value!.domain);
      });

      capturedHandler(notification(
        type: 'ValueChange',
        paramPath: 'Device.Hosts.Host.1.Active',
      ));
      await Future.delayed(Duration.zero);

      expect(domains, [InvalidationDomain.connectedDevices]);
      container.dispose();
    });

    test('ObjectCreation → obj_creation.obj_path', () async {
      final container = createContainer();
      final domains = <InvalidationDomain>[];
      container.listen(sseInvalidationProvider, (_, next) {
        if (next.hasValue) domains.add(next.value!.domain);
      });

      capturedHandler(notification(
        type: 'ObjectCreation',
        objPath: 'Device.Hosts.Host.5.',
      ));
      await Future.delayed(Duration.zero);

      expect(domains, [InvalidationDomain.connectedDevices]);
      container.dispose();
    });

    test('ObjectDeletion → obj_deletion.obj_path', () async {
      final container = createContainer();
      final domains = <InvalidationDomain>[];
      container.listen(sseInvalidationProvider, (_, next) {
        if (next.hasValue) domains.add(next.value!.domain);
      });

      capturedHandler(notification(
        type: 'ObjectDeletion',
        objPath: 'Device.Hosts.Host.3.',
      ));
      await Future.delayed(Duration.zero);

      expect(domains, [InvalidationDomain.connectedDevices]);
      container.dispose();
    });

    test('unknown type → null (no domain emitted)', () async {
      final container = createContainer();
      final domains = <InvalidationDomain>[];
      container.listen(sseInvalidationProvider, (_, next) {
        if (next.hasValue) domains.add(next.value!.domain);
      });

      capturedHandler(notification(type: 'OperationComplete'));
      await Future.delayed(Duration.zero);

      expect(domains, isEmpty);
      container.dispose();
    });
  });

  // ---------------------------------------------------------------------------
  // _mapToDomain path matching
  // ---------------------------------------------------------------------------
  group('_mapToDomain path matching', () {
    late ProviderContainer container;
    late List<InvalidationDomain> domains;

    setUp(() {
      container = createContainer();
      domains = [];
      container.listen(sseInvalidationProvider, (_, next) {
        if (next.hasValue) domains.add(next.value!.domain);
      });
    });

    tearDown(() => container.dispose());

    Future<void> sendAndExpect(
      String path,
      InvalidationDomain expected, {
      String type = 'ValueChange',
    }) async {
      domains.clear();
      if (type == 'ValueChange') {
        capturedHandler(notification(type: type, paramPath: path));
      } else {
        capturedHandler(notification(type: type, objPath: path));
      }
      await Future.delayed(Duration.zero);
      expect(domains, [expected], reason: 'path: $path');
    }

    Future<void> sendAndExpectEmpty(
      String path, {
      String type = 'ValueChange',
    }) async {
      domains.clear();
      if (type == 'ValueChange') {
        capturedHandler(notification(type: type, paramPath: path));
      } else {
        capturedHandler(notification(type: type, objPath: path));
      }
      await Future.delayed(Duration.zero);
      expect(domains, isEmpty, reason: 'path: $path');
    }

    test('Device.Hosts.Host.* → connectedDevices', () async {
      await sendAndExpect(
          'Device.Hosts.Host.1.Active', InvalidationDomain.connectedDevices);
    });

    test('Device.WiFi.SSID.* → wifiSsids', () async {
      await sendAndExpect(
          'Device.WiFi.SSID.2.SSID', InvalidationDomain.wifiSsids);
    });

    test('Device.WiFi.Radio.* → wifiRadios', () async {
      await sendAndExpect(
          'Device.WiFi.Radio.1.Channel', InvalidationDomain.wifiRadios);
    });

    test('Device.WiFi.AccessPoint.*.AssociatedDevice.* → wifiClients',
        () async {
      await sendAndExpect(
        'Device.WiFi.AccessPoint.1.AssociatedDevice.3.MACAddress',
        InvalidationDomain.wifiClients,
      );
    });

    test('Device.WiFi.AccessPoint.* (no AssociatedDevice) → wifiAccessPoints',
        () async {
      await sendAndExpect(
        'Device.WiFi.AccessPoint.1.SSIDReference',
        InvalidationDomain.wifiAccessPoints,
      );
    });

    test('Device.NAT.PortMapping.* → portForwarding', () async {
      await sendAndExpect(
        'Device.NAT.PortMapping.1.ExternalPort',
        InvalidationDomain.portForwarding,
      );
    });

    test('Device.Firewall.DMZ.* → dmz', () async {
      await sendAndExpect('Device.Firewall.DMZ.Enable', InvalidationDomain.dmz);
    });

    test('Device.Firewall.Chain.* → firewallRules', () async {
      await sendAndExpect(
        'Device.Firewall.Chain.1.Rule.1.SourceIP',
        InvalidationDomain.firewallRules,
      );
    });

    test('Device.DHCPv4.*.Client.* (not StaticAddress) → dhcpClients',
        () async {
      await sendAndExpect(
        'Device.DHCPv4.Server.Pool.1.Client.2.IPAddress',
        InvalidationDomain.dhcpClients,
      );
    });

    test('a new lease (Pool.{i}.ClientNumberOfEntries) → dhcpClients',
        () async {
      // dhcp-clients-02 is a ValueChange on the pool table; a new lease fires
      // as the pool's client count, with no `Client.` in the path.
      await sendAndExpect(
        'Device.DHCPv4.Server.Pool.4.ClientNumberOfEntries',
        InvalidationDomain.dhcpClients,
      );
    });

    test('Pool.{i}.StaticAddressNumberOfEntries → dhcpReservations', () async {
      await sendAndExpect(
        'Device.DHCPv4.Server.Pool.4.StaticAddressNumberOfEntries',
        InvalidationDomain.dhcpReservations,
      );
    });

    test('the pool range and mask → dhcpPoolSettings', () async {
      // The values a LAN subnet change moves after the Set has returned
      // (PrivacyGUI#1729): MinAddress / MaxAddress follow the new mask late.
      await sendAndExpect(
        'Device.DHCPv4.Server.Pool.4.MinAddress',
        InvalidationDomain.dhcpPoolSettings,
      );
      await sendAndExpect(
        'Device.DHCPv4.Server.Pool.4.MaxAddress',
        InvalidationDomain.dhcpPoolSettings,
      );
      await sendAndExpect(
        'Device.DHCPv4.Server.Pool.4.SubnetMask',
        InvalidationDomain.dhcpPoolSettings,
      );
    });

    test('other Pool.{i} settings → dhcpPoolSettings, not the DHCP lists',
        () async {
      await sendAndExpect(
        'Device.DHCPv4.Server.Pool.4.LeaseTime',
        InvalidationDomain.dhcpPoolSettings,
      );
    });

    test('the app subscribes the pool settings this mapping relies on', () {
      // lanDataProvider learns the pool the router settled on after a mask
      // change only from these ValueChanges (PrivacyGUI#1729). They arrive
      // because a core subscription covers the whole pool table; one narrowed
      // to the Client table would drop them with nothing else failing.
      bool subscribed(String path) => coreSubscriptions
          .any((s) => s.$2 == 'ValueChange' && path.startsWith(s.$3));

      for (final leaf in ['MinAddress', 'MaxAddress', 'SubnetMask']) {
        expect(subscribed('Device.DHCPv4.Server.Pool.1.$leaf'), isTrue,
            reason: 'no core ValueChange subscription covers Pool.{i}.$leaf');
      }
    });

    test('Device.DHCPv4.*.StaticAddress.* → dhcpReservations', () async {
      await sendAndExpect(
        'Device.DHCPv4.Server.Pool.1.StaticAddress.1.Chaddr',
        InvalidationDomain.dhcpReservations,
      );
    });

    test('Device.Routing.Router.*.IPv4Forwarding.* → staticRouting', () async {
      await sendAndExpect(
        'Device.Routing.Router.1.IPv4Forwarding.1.DestIPAddress',
        InvalidationDomain.staticRouting,
      );
    });

    // This branch was the only one in `_mapToDomain` with no test, and it is one of
    // the few whose path IS actually subscribed (`subscriptions.g.dart` requests
    // ValueChange on `Device.Ethernet.Interface.`). So until now, deleting the
    // `ethernetInterfaces` branch would have left every test in this file green
    // while breaking a mapping the device really exercises.
    //
    // Coverage here ran inverse to reachability: eleven branches were tested, seven
    // of them for domains no subscription can produce, and the untested one was live.
    test('Device.Ethernet.Interface.* → ethernetInterfaces', () async {
      await sendAndExpect(
        'Device.Ethernet.Interface.1.Status',
        InvalidationDomain.ethernetInterfaces,
      );
    });

    // The payload the router sends when the hardware privacy switch or a save
    // changes the mode, measured on 2.0.4.26102917 (PrivacyGUI#1755).
    test('the MAC filter mode leaf → macFilter', () async {
      await sendAndExpect(
        'Device.WiFi.DataElements.Network.X_LINKSYS_MACFilterMode',
        InvalidationDomain.macFilter,
      );
    });

    test('another Network leaf is not macFilter', () async {
      await sendAndExpectEmpty('Device.WiFi.DataElements.Network.ControllerID');
    });

    test('the app subscribes the MAC filter mode leaf, not the Network object',
        () {
      // The menu's Instant Privacy badge learns of a switch move only from this
      // ValueChange. The whole `Network.` object would push every mesh change.
      final mode = coreSubscriptions.where((s) =>
          s.$2 == 'ValueChange' &&
          s.$3 == 'Device.WiFi.DataElements.Network.X_LINKSYS_MACFilterMode');
      expect(mode, hasLength(1),
          reason: 'no core ValueChange subscription on the mode leaf');
      expect(
          coreSubscriptions
              .where((s) => s.$3 == 'Device.WiFi.DataElements.Network.'),
          isEmpty);
    });

    // The payloads the controller sends when an agent leaves and rejoins the mesh,
    // measured on 2.0.4.26111122 (PrivacyGUI#1828).
    test('a node leaving DataElements (ObjectDeletion) → meshNodes', () async {
      await sendAndExpect(
        'Device.WiFi.DataElements.Network.Device.5.',
        InvalidationDomain.meshNodes,
        type: 'ObjectDeletion',
      );
    });

    test('a node joining DataElements (ObjectCreation) → meshNodes', () async {
      await sendAndExpect(
        'Device.WiFi.DataElements.Network.Device.6.',
        InvalidationDomain.meshNodes,
        type: 'ObjectCreation',
      );
    });

    test('a node row without the trailing dot is still meshNodes', () async {
      await sendAndExpect(
        'Device.WiFi.DataElements.Network.Device.5',
        InvalidationDomain.meshNodes,
        type: 'ObjectDeletion',
      );
    });

    test('an object event on a row nested under a node is not meshNodes',
        () async {
      await sendAndExpectEmpty(
        'Device.WiFi.DataElements.Network.Device.1.Radio.1.BSS.2.STA.7.',
        type: 'ObjectCreation',
      );
    });

    test('a value under the node table is not meshNodes', () async {
      await sendAndExpectEmpty(
          'Device.WiFi.DataElements.Network.Device.5.MultiAPDevice.Backhaul.LinkType');
    });

    test('the node table prefix does not take the MAC filter mode leaf',
        () async {
      await sendAndExpect(
        'Device.WiFi.DataElements.Network.X_LINKSYS_MACFilterMode',
        InvalidationDomain.macFilter,
      );
    });

    test('the app subscribes the node table\'s object events, not its values',
        () {
      // The topology learns of a node joining or leaving only from these two. A
      // ValueChange on the table would push every node metric as it moves.
      const table = 'Device.WiFi.DataElements.Network.Device.';
      final onTable = coreSubscriptions.where((s) => s.$3 == table);
      expect(onTable.map((s) => s.$2),
          unorderedEquals(['ObjectCreation', 'ObjectDeletion']));
    });

    // What an update moves: the client's Status and LastError, and its host
    // name's Status and LastUpdate (PrivacyGUI#641).
    test('a DDNS client status → dynamicDns', () async {
      await sendAndExpect(
        'Device.DynamicDNS.Client.1.Status',
        InvalidationDomain.dynamicDns,
      );
    });

    test('a DDNS host name status → dynamicDns', () async {
      await sendAndExpect(
        'Device.DynamicDNS.Client.1.Hostname.1.Status',
        InvalidationDomain.dynamicDns,
      );
    });

    test('the app subscribes the DDNS client table', () {
      // The page's status follows an update only through this ValueChange; it
      // covers the host names, which are rows of the client table.
      expect(
        coreSubscriptions.where((s) =>
            s.$2 == 'ValueChange' && s.$3 == 'Device.DynamicDNS.Client.'),
        hasLength(1),
      );
    });

    test('path with .Stats. → filtered out (null)', () async {
      await sendAndExpectEmpty(
          'Device.WiFi.SSID.2.Stats.UnicastPacketsReceived');
    });

    // What keeps the Live map moving (#2145). The router checks its ValueChange
    // subscriptions every 30–60 s, and while any device passes traffic the
    // Hosts counters are what it finds changed (M62 2.0.5.26121614,
    // 2026-12-31: ~12 a minute, all WANStats). Each one re-reads the devices
    // and DataElements, which carries every client's signal and rate. The
    // `.Stats.` filter must not take them: `WANStats` has no dot before
    // `Stats`.
    test('a Hosts traffic counter (WANStats) → connectedDevices', () async {
      await sendAndExpect('Device.Hosts.Host.3.WANStats.BytesSent',
          InvalidationDomain.connectedDevices);
      await sendAndExpect('Device.Hosts.Host.1.WANStats.PacketsReceived',
          InvalidationDomain.connectedDevices);
    });

    test('the app subscribes the values of the whole Hosts table', () {
      // Not a list of leaves: the traffic counters above reach the app only
      // because the ValueChange is on the table.
      expect(
        coreSubscriptions.where(
            (s) => s.$2 == 'ValueChange' && s.$3 == 'Device.Hosts.Host.'),
        hasLength(1),
      );
    });

    test('unrecognized path → null', () async {
      await sendAndExpectEmpty('Device.SomethingUnknown.Foo.Bar');
    });

    test('empty path → null', () async {
      await sendAndExpectEmpty('');
    });
  });

  // ---------------------------------------------------------------------------
  // WAN status classification (resolved instance, not hardcoded .2.)
  // ---------------------------------------------------------------------------
  group('WAN status classification', () {
    /// Emits a notification for [path] against a container whose resolved WAN
    /// interface path is [wanPath], and returns the domains produced.
    ///
    /// Awaits [wanInterfacePathProvider] first so the classifier reads the
    /// overridden path synchronously.
    Future<List<InvalidationDomain>> classify(
      String path, {
      required String? wanPath,
    }) async {
      final container = createContainer(wanPath: wanPath);
      addTearDown(container.dispose);
      await container.read(wanInterfacePathProvider.future);

      final domains = <InvalidationDomain>[];
      container.listen(sseInvalidationProvider, (_, next) {
        if (next.hasValue) domains.add(next.value!.domain);
      });

      capturedHandler(notification(type: 'ValueChange', paramPath: path));
      await Future.delayed(Duration.zero);
      return domains;
    }

    test('default WAN (Interface.2) → wanStatus', () async {
      expect(
        await classify('Device.IP.Interface.2.Status',
            wanPath: 'Device.IP.Interface.2.'),
        [InvalidationDomain.wanStatus],
      );
    });

    test('WAN resolved to a non-2 instance still classifies as wanStatus',
        () async {
      // Proves the hardcoded `.2.` assumption is gone: a firmware whose WAN
      // lands on Interface.4 must still trigger wanStatus.
      expect(
        await classify('Device.IP.Interface.4.Status',
            wanPath: 'Device.IP.Interface.4.'),
        [InvalidationDomain.wanStatus],
      );
    });

    test('before the WAN resolves, no IP.Interface path is wanStatus',
        () async {
      // No guessed Interface.2 while the WAN is unknown.
      expect(
        await classify('Device.IP.Interface.2.Status', wanPath: null),
        isEmpty,
      );
    });

    test('an unresolved WAN path is re-resolved, and a later event matches',
        () async {
      when(() => mockManager.addWildcardHandler(any()))
          .thenAnswer((invocation) {
        capturedHandler =
            invocation.positionalArguments[0] as SseNotificationHandler;
        return () {};
      });
      var resolved = false;
      final container = ProviderContainer(overrides: [
        sseManagerProvider.overrideWithValue(mockManager),
        wanInterfacePathProvider.overrideWith(
            (ref) async => resolved ? 'Device.IP.Interface.5.' : null),
        wanInterfacePathRetryIntervalProvider.overrideWithValue(Duration.zero),
      ]);
      addTearDown(container.dispose);
      final domains = <InvalidationDomain>[];
      container.listen(sseInvalidationProvider, (_, next) {
        if (next.hasValue) domains.add(next.value!.domain);
      });
      await container.read(wanInterfacePathProvider.future);

      // The router is reachable again; this event finds no WAN path yet and
      // starts a new resolve itself — nothing else reads the provider.
      resolved = true;
      capturedHandler(notification(
          type: 'ValueChange', paramPath: 'Device.IP.Interface.5.Status'));
      await Future.delayed(Duration.zero);
      capturedHandler(notification(
          type: 'ValueChange', paramPath: 'Device.IP.Interface.5.Status'));
      await Future.delayed(Duration.zero);

      expect(domains, [InvalidationDomain.wanStatus]);
    });

    test('non-WAN IP.Interface instance does NOT classify as wanStatus',
        () async {
      // LAN (Interface.1) changes arrive on the same subtree subscription but
      // must not be mistaken for WAN status.
      expect(
        await classify('Device.IP.Interface.1.Status',
            wanPath: 'Device.IP.Interface.2.'),
        isEmpty,
      );
    });
  });

  // ---------------------------------------------------------------------------
  // Provider behavior
  // ---------------------------------------------------------------------------
  group('Provider behavior', () {
    test('manager null → Stream.empty()', () async {
      final container = ProviderContainer(
        overrides: [
          sseManagerProvider.overrideWithValue(null),
        ],
      );

      final sub = container.listen(sseInvalidationProvider, (_, __) {});
      await Future.delayed(Duration.zero);

      // Provider should build without error; no events emitted
      expect(sub.read(), isA<AsyncValue<InvalidationEvent>>());
      container.dispose();
    });

    test('adds wildcard handler on creation', () {
      final container = createContainer();
      // Force build
      container.read(sseInvalidationProvider);

      verify(() => mockManager.addWildcardHandler(any())).called(1);
      container.dispose();
    });

    test('dispose removes handler', () {
      bool cleanupCalled = false;
      when(() => mockManager.addWildcardHandler(any())).thenAnswer((_) {
        return () => cleanupCalled = true;
      });

      final container = ProviderContainer(
        overrides: [
          sseManagerProvider.overrideWithValue(mockManager),
        ],
      );
      container.listen(sseInvalidationProvider, (_, __) {});
      container.dispose();

      expect(cleanupCalled, isTrue);
    });

    test('multiple notifications → multiple domain events', () async {
      final container = createContainer();
      final domains = <InvalidationDomain>[];
      container.listen(sseInvalidationProvider, (_, next) {
        if (next.hasValue) domains.add(next.value!.domain);
      });

      capturedHandler(notification(
        type: 'ValueChange',
        paramPath: 'Device.Hosts.Host.1.Active',
      ));
      capturedHandler(notification(
        type: 'ObjectCreation',
        objPath: 'Device.WiFi.SSID.1.',
      ));
      capturedHandler(notification(
        type: 'ValueChange',
        paramPath: 'Device.NAT.PortMapping.1.Enable',
      ));
      await Future.delayed(Duration.zero);

      expect(domains, [
        InvalidationDomain.connectedDevices,
        InvalidationDomain.wifiSsids,
        InvalidationDomain.portForwarding,
      ]);
      container.dispose();
    });

    // -------------------------------------------------------------------------
    // Consecutive events carrying the SAME domain.
    //
    // The test above emits three DIFFERENT domains, so consecutive values are
    // never equal and it stays green under any `updateShouldNotify` policy —
    // it cannot detect collapsing. The two tests below can.
    //
    // These began life (#1503) as *characterization* tests: the provider emitted
    // a bare `InvalidationDomain`, so two same-domain events were `==`, and they
    // both reached listeners only because riverpod 2.6.1 notifies
    // unconditionally for data -> data on async providers
    // (`riverpod-2.6.1/lib/src/async_notifier/base.dart:177`
    //  handleUpdateShouldNotify: `return true`). Any move to an `==`-based
    // predicate would silently drop the second one, and all 13
    // `ref.listen(sseInvalidationProvider, ...)` call sites would stop
    // refetching on the repeat.
    //
    // #1501 Task B removed that dependency: the provider now emits an
    // `InvalidationEvent` carrying a monotonic `seq`, so consecutive events are
    // never `==` regardless of policy. So each test below now asserts BOTH
    // halves — the domain sequence (unchanged from #1503, which is the proof the
    // refactor preserved behaviour) and the inequality that is the reason it no
    // longer needs the old contract.
    //
    // Their role changed with that: detector -> guard. They pass under either
    // policy now, which is the intended outcome; what they still catch is
    // anyone removing the tag.
    // -------------------------------------------------------------------------
    test('same domain twice → two separate notifications', () async {
      final container = createContainer();
      final events = <InvalidationEvent>[];
      container.listen(sseInvalidationProvider, (_, next) {
        if (next.hasValue) events.add(next.value!);
      });

      // Two independent SSE arrivals for the same subtree — e.g. the user
      // renames a guest SSID, then changes its security mode. Awaiting between
      // them models real arrival timing rather than one batched drain.
      capturedHandler(notification(
        type: 'ValueChange',
        paramPath: 'Device.WiFi.SSID.1.SSID',
      ));
      await Future.delayed(Duration.zero);
      capturedHandler(notification(
        type: 'ValueChange',
        paramPath: 'Device.WiFi.SSID.1.SSID',
      ));
      await Future.delayed(Duration.zero);

      expect(
        events.map((e) => e.domain),
        [InvalidationDomain.wifiSsids, InvalidationDomain.wifiSsids],
        reason: 'the second same-domain event must still reach listeners; '
            'collapsing it means the second change is never refetched',
      );
      expect(
        events.first,
        isNot(equals(events.last)),
        reason: 'the seq tag must make the pair unequal, so delivery of the '
            'second event does not depend on the notify policy (#1501 AC-B1)',
      );
      expect(events.map((e) => e.seq), [0, 1],
          reason: 'seq is monotonic per provider instance');
      container.dispose();
    });

    test('creation then deletion of the same object → two notifications',
        () async {
      final container = createContainer();
      final events = <InvalidationEvent>[];
      container.listen(sseInvalidationProvider, (_, next) {
        if (next.hasValue) events.add(next.value!);
      });

      // A host joins then leaves. Both map to `connectedDevices`, so the pair
      // was indistinguishable by value before the seq tag — if the second
      // collapsed, the device list kept showing a host that had already gone.
      capturedHandler(notification(
        type: 'ObjectCreation',
        objPath: 'Device.Hosts.Host.7.',
      ));
      await Future.delayed(Duration.zero);
      capturedHandler(notification(
        type: 'ObjectDeletion',
        objPath: 'Device.Hosts.Host.7.',
      ));
      await Future.delayed(Duration.zero);

      expect(
        events.map((e) => e.domain),
        [
          InvalidationDomain.connectedDevices,
          InvalidationDomain.connectedDevices,
        ],
        reason: 'ObjectCreation and ObjectDeletion collapse to the same domain '
            'value, so the deletion is only observable as a second event',
      );
      expect(
        events.first,
        isNot(equals(events.last)),
        reason: 'the seq tag must make the pair unequal (#1501 AC-B1)',
      );
      container.dispose();
    });
  });
}
