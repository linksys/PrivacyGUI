/// Composed scenes for `usp_internet_settings_view` — the golden suite's eight states
/// and the gate's one.
///
/// Moved here from
/// `test/golden_test/page/internet_settings/fixtures/internet_settings_test_data.dart`
/// by #1380 (wave 4), for the reason `dmz_scene_data.dart` records: the layout gate may
/// not import from `test/golden_test/` (#1361), and one fixture read by both suites
/// beats two that can disagree.
library;

import 'package:privacy_gui/page/internet_settings/models/ppp_connection_trigger.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/framework/preservable.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_feature_state.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_read_only_info.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_settings.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_status.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_internet_settings_form.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_wan_connection_type.dart';

// =============================================================================
// Forms — one per connection type
// =============================================================================

const dhcpForm = UspInternetSettingsForm(
  connectionType: UspWanConnectionType.dhcp,
  mtu: 1500,
  wanMacAddress: 'AA:BB:CC:DD:EE:FF',
  ipv6Enabled: false,
  dhcpv6Enabled: false,
  vlanEnabled: false,
  vlanId: 0,
);

const staticIpForm = UspInternetSettingsForm(
  connectionType: UspWanConnectionType.staticIp,
  staticIpAddress: '192.168.1.100',
  subnetMask: '255.255.255.0',
  defaultGateway: '192.168.1.1',
  dnsServer1: '8.8.8.8',
  dnsServer2: '8.8.4.4',
  dnsServer3: '',
  mtu: 1500,
  wanMacAddress: 'AA:BB:CC:DD:EE:FF',
  ipv6Enabled: false,
  dhcpv6Enabled: false,
  vlanEnabled: false,
  vlanId: 0,
);

const pppoeForm = UspInternetSettingsForm(
  connectionType: UspWanConnectionType.pppoe,
  pppUsername: 'user@isp.com',
  pppPassword: 'secret123',
  pppoeServiceName: 'ISP_PPPoE',
  connectionTrigger: PppConnectionTrigger.alwaysOn,
  idleDisconnectTime: 300,
  lcpEchoInterval: 30,
  mtu: 1492,
  wanMacAddress: 'AA:BB:CC:DD:EE:FF',
  ipv6Enabled: false,
  dhcpv6Enabled: false,
  vlanEnabled: false,
  vlanId: 0,
);

// Bridge carries a real MTU like any other form: the optional section paints a
// fixed `Auto` row for bridge without reading the number, and the notifier no
// longer rewrites it on the way in, so a bridge scene holding 0 would be a state
// the app cannot reach.
const bridgeForm = UspInternetSettingsForm(
  connectionType: UspWanConnectionType.bridge,
  mtu: 1500,
  wanMacAddress: '',
  ipv6Enabled: false,
  dhcpv6Enabled: false,
  vlanEnabled: false,
  vlanId: 0,
);

/// PPTP over a static underlay (1.0 useStaticSettings), Keep Alive.
const pptpStaticUnderlayForm = UspInternetSettingsForm(
  connectionType: UspWanConnectionType.pptp,
  serverAddress: '203.0.113.10',
  underlayStatic: true,
  underlayIpAddress: '198.51.100.10',
  underlaySubnetMask: '255.255.255.0',
  underlayGateway: '198.51.100.1',
  underlayDns1: '8.8.8.8',
  underlayDns2: '8.8.4.4',
  underlayDns3: '1.1.1.1',
  pppUsername: 'vpnuser',
  pppPassword: 'secret123',
  connectionTrigger: PppConnectionTrigger.alwaysOn,
  lcpEchoInterval: 30,
  mtu: 1460,
  wanMacAddress: 'AA:BB:CC:DD:EE:FF',
);

/// L2TP on demand, idle time in minutes; L2TP offers no underlay.
const l2tpOnDemandForm = UspInternetSettingsForm(
  connectionType: UspWanConnectionType.l2tp,
  serverAddress: '203.0.113.20',
  pppUsername: 'vpnuser',
  pppPassword: 'secret123',
  connectionTrigger: PppConnectionTrigger.onDemand,
  idleDisconnectTime: 15,
  mtu: 1460,
  wanMacAddress: 'AA:BB:CC:DD:EE:FF',
);

/// Static IP with every field the page checks failing at once (netmngr 036):
/// a reserved IP, a mask that is not contiguous, an empty gateway, an empty
/// DNS 1, a reserved DNS 2 and a malformed DNS 3.
final staticIpValidationErrorForm = staticIpForm.copyWith(
  staticIpAddress: '127.0.0.1',
  subnetMask: '255.0.255.0',
  defaultGateway: '',
  dnsServer1: '',
  dnsServer2: '224.0.0.1',
  dnsServer3: 'bad',
);

/// PPTP over DHCP, the underlay switch off.
final pptpDhcpUnderlayForm =
    pptpStaticUnderlayForm.copyWith(underlayStatic: false);

/// PPTP with no server: where a DHCP → PPTP save leaves the router when the
/// tunnel step is refused after the WAN row and the PPP link have landed, and
/// so what the page shows once it reads the router back (issue #1711).
final pptpWithoutServerForm = pptpDhcpUnderlayForm.copyWith(serverAddress: '');

/// L2TP on Keep Alive, read-only.
final l2tpKeepAliveForm = l2tpOnDemandForm.copyWith(
    connectionTrigger: PppConnectionTrigger.alwaysOn, lcpEchoInterval: 60);

/// DHCP with WAN VLAN tagging switched on over the shipped row: the field holds
/// its ID 1, which the page refuses (issue #1754), so the ID shows its error.
final dhcpVlanShippedIdForm = dhcpForm.copyWith(vlanEnabled: true, vlanId: 1);

/// PPTP with WAN VLAN tagging on, which the tunnel block draws as a field.
final pptpVlanForm =
    pptpDhcpUnderlayForm.copyWith(vlanEnabled: true, vlanId: 100);

/// L2TP with WAN VLAN tagging on, drawn as a read-only row.
final l2tpVlanForm = l2tpKeepAliveForm.copyWith(vlanEnabled: true, vlanId: 100);

/// PPPoE in edit mode shows the Keep Alive interval as a field.
final pppoeKeepAliveForm = pppoeForm.copyWith(lcpEchoInterval: 30);

/// Every PPTP field the page checks fails at once: a hostname server, an
/// empty user name and password, an interval below 20, and a static underlay
/// with a bad IP, mask, gateway and DNS. The gateway is reserved, since with
/// no valid IP and mask there is no subnet to check it against.
final pptpValidationErrorForm = pptpStaticUnderlayForm.copyWith(
  serverAddress: 'vpn.example.com',
  pppUsername: '',
  pppPassword: '',
  lcpEchoInterval: 10,
  underlayIpAddress: '127.0.0.1',
  underlaySubnetMask: '255.0.255.0',
  underlayGateway: '0.0.0.1',
  underlayDns1: '',
  underlayDns2: '224.0.0.1',
  underlayDns3: 'bad',
);

/// On Demand with an idle time over 9999 minutes, and a reserved server.
final l2tpValidationErrorOnDemandForm = l2tpOnDemandForm.copyWith(
  serverAddress: '0.0.0.1',
  pppUsername: 'a' * 256,
  idleDisconnectTime: 10000,
);

const ipv6EnabledForm = UspInternetSettingsForm(
  connectionType: UspWanConnectionType.dhcp,
  mtu: 1500,
  wanMacAddress: 'AA:BB:CC:DD:EE:FF',
  ipv6Enabled: true,
  dhcpv6Enabled: true,
  ipv6rdEnabled: true,
  ipv6rdPrefix: '2001:db8::/32',
  ipv6rdIpv4MaskLength: 8,
  ipv6rdBorderRelay: '192.0.2.1',
  vlanEnabled: false,
  vlanId: 0,
);

// =============================================================================
// Read-only info for display
// =============================================================================

const defaultReadOnlyInfo = InternetSettingsReadOnlyInfo(
  pppConnectionStatus: '',
  dhcpv6Duid: '',
);

const bridgeReadOnlyInfo = InternetSettingsReadOnlyInfo(
  pppConnectionStatus: '',
  dhcpv6Duid: '',
  hostName: 'Community00080',
);

const pppoeReadOnlyInfo = InternetSettingsReadOnlyInfo(
  pppConnectionStatus: 'Connected',
  dhcpv6Duid: '',
);

const ipv6ReadOnlyInfo = InternetSettingsReadOnlyInfo(
  pppConnectionStatus: '',
  dhcpv6Duid: '00:01:00:01:2a:3b:4c:5d:aa:bb:cc:dd:ee:ff',
);

// =============================================================================
// State builders
// =============================================================================

/// The one VLAN row FW 2.0.4 ships, the WAN's (issue #1754 bench, 2.0.4.26111203).
const wanVlanRow = 'Device.Ethernet.VLANTermination.1.';

/// [mtuModeSupported] defaults to true — the device reported
/// `X_LINKSYS_MTUMode`, which every shipping FLWRT2 does, so an editing scene
/// draws the Auto MTU toggle. Pass false for the pre-`feed_bbf#128` shape.
///
/// [vlanInstancePath] defaults to [wanVlanRow], which every FLWRT2 router on
/// 2.0.4 has, so a scene draws its VLAN switch. Pass null for a router without
/// one, which draws none.
InternetSettingsFeatureState dataState(
  UspInternetSettingsForm form, {
  InternetSettingsReadOnlyInfo readOnlyInfo =
      const InternetSettingsReadOnlyInfo(),
  bool isEditing = false,
  String? pppInstancePath,
  String? vlanInstancePath = wanVlanRow,
  bool mtuModeSupported = true,
}) {
  final settings = InternetSettingsSettings(form: form);
  return InternetSettingsFeatureState(
    settings: Preservable(original: settings, current: settings),
    status: InternetSettingsStatus(
      isLoading: false,
      isEditing: isEditing,
      readOnlyInfo: readOnlyInfo,
      pppRowId: uspRowIdOrNull(pppInstancePath),
      vlanRowId: uspRowIdOrNull(vlanInstancePath),
      mtuModeSupported: mtuModeSupported,
    ),
  );
}

InternetSettingsFeatureState dirtyState({
  UspInternetSettingsForm originalForm = dhcpForm,
  UspInternetSettingsForm editedForm = const UspInternetSettingsForm(
    connectionType: UspWanConnectionType.dhcp,
    mtu: 1400,
    wanMacAddress: 'FF:EE:DD:CC:BB:AA',
    ipv6Enabled: false,
    dhcpv6Enabled: false,
    vlanEnabled: true,
    vlanId: 100,
  ),
  bool isSaving = false,
}) {
  final original = InternetSettingsSettings(form: originalForm);
  final current = InternetSettingsSettings(form: editedForm);
  return InternetSettingsFeatureState(
    settings: Preservable(original: original, current: current),
    status: InternetSettingsStatus(
      isLoading: false,
      isSaving: isSaving,
      isEditing: true,
      activeMutation: isSaving ? 'save' : null,
      readOnlyInfo: defaultReadOnlyInfo,
      vlanRowId: uspRowIdOrNull(wanVlanRow),
      mtuModeSupported: true,
    ),
  );
}

InternetSettingsFeatureState get errorState => InternetSettingsFeatureState(
      settings: Preservable(
        original: InternetSettingsSettings.empty(),
        current: InternetSettingsSettings.empty(),
      ),
      status: const InternetSettingsStatus(
        isLoading: false,
        error: ConnectivityError(detail: 'Connection failed'),
      ),
    );

// =============================================================================
// The gate scene
// =============================================================================

/// The WAN form every `page.internet_settings` cell is measured against.
///
/// PPPoE with IPv6, a 6rd tunnel and a VLAN all on, which is not a router anybody
/// ships — it is the union of every conditional row this page can draw:
///
/// - **PPPoE** is the connection type with the most read-only rows: username, service
///   name, connection mode and PPP status, against `dhcp`'s zero and `staticIp`'s four.
///   `bridge` is the opposite extreme and would also flip the optional section to a
///   one-row `auto` and disable both renew buttons.
/// - **`vlanEnabled`** adds the fifth and sixth PPPoE rows, VLAN ID and VLAN
///   priority, which render only under it. The priority is left at none, whose
///   localized word is longer than a digit.
/// - **`ipv6rdEnabled`** adds the three 6rd rows — prefix, prefix length, border relay
///   — which render only under it, and the prefix is the page's longest value string.
/// - The two IPv6 switches and the DUID row render unconditionally; setting both
///   switches on is cosmetic here, and said so rather than left to look load-bearing.
const gateInternetSettingsForm = UspInternetSettingsForm(
  connectionType: UspWanConnectionType.pppoe,
  pppUsername: 'user@isp.com',
  pppPassword: 'secret123',
  pppoeServiceName: 'ISP_PPPoE',
  connectionTrigger: PppConnectionTrigger.alwaysOn,
  idleDisconnectTime: 300,
  lcpEchoInterval: 30,
  mtu: 1492,
  wanMacAddress: 'AA:BB:CC:DD:EE:FF',
  ipv6Enabled: true,
  dhcpv6Enabled: true,
  ipv6rdEnabled: true,
  ipv6rdPrefix: '2001:db8::/32',
  ipv6rdIpv4MaskLength: 8,
  ipv6rdBorderRelay: '192.0.2.1',
  vlanEnabled: true,
  vlanId: 100,
);

/// Every read-only string the page can paint, all non-empty.
///
/// Each one is a branch: `pppConnectionStatus` fills the PPP status row, and
/// `dhcpv6Duid` fills the DUID row — a 39-character value, the longest the page renders,
/// and the reason this scene does not reuse `defaultReadOnlyInfo`, which leaves it empty.
///
/// ⚠️ THE WAN ADDRESS IS NO LONGER ONE OF THESE BRANCHES. This scene used to carry
/// `staticIpAddress`, and this comment used to say it was "what makes the banner's status
/// dot active and the IPv4 renew card show an address instead of `--`". Since #1587
/// Phase 2 both of those read `wanDataProvider` (L1), so the address a cell renders comes
/// from that provider's override, NOT from here — and `internetSettingsOverrides()` does
/// not override it. Any cell that wants a rendered address must override
/// `wanDataProvider` itself; see `usp_connection_status_banner_test.dart` for the shape.
const gateInternetSettingsReadOnlyInfo = InternetSettingsReadOnlyInfo(
  pppConnectionStatus: 'Connected',
  dhcpv6Duid: '00:01:00:01:2a:3b:4c:5d:aa:bb:cc:dd:ee:ff',
);

/// The router shape every `page.internet_settings` cell is measured against.
///
/// **Not editing, and that is the load-bearing half of this scene.** Every section
/// swaps `UspInfoRow` for `AppTextFormField` under `isEditing`, and a stack of
/// full-width form fields is the *easier* layout: a field owns its whole row, so the
/// only thing that can overflow is its label. `UspInfoRow` is a fixed-width label box
/// beside an `Expanded` value on one line, which is the shape this wave has already
/// found twice. Read-only also keeps `UspRenewSection` — it renders only
/// `if (!isEditing)` — and its two renew cards are label-column-plus-button rows, the
/// same shape again.
///
/// The second consequence is the bottom bar: `_buildBottomBar` returns null unless
/// `isEditing`, so a read-only scene has none, which is what `dmz_scene_data.dart`
/// argues for — `UiKitBottomBarConfig` is ui_kit's own widget and out of scope
/// per #1380.
final gateInternetSettingsState = dataState(
  gateInternetSettingsForm,
  readOnlyInfo: gateInternetSettingsReadOnlyInfo,
  pppInstancePath: 'Device.PPP.Interface.1.',
);
