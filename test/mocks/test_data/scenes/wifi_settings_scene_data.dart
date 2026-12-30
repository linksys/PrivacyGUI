// Composed scenes, not builders — see `test/mocks/test_data/` one directory up.
//
// The two are different kinds of fixture and used to be different kinds of file
// with the same name: `wifi_settings_test_data.dart` existed here and there with
// different contents, and `devices_test_data.dart` did too. CLAUDE.md documents
// exactly one location for test data, so an author autocompleting the wrong import
// got a fixture that did not match the provider overrides it was paired with —
// which for a page- or card-family cell renders `AppLoader` instead of the page,
// the failure `PageSurfaceCase.requires` exists to catch and which reads as green
// in any suite that does not use it.
//
// The split, as the names now say it:
//
// * `test_data/<feature>_test_data.dart` — a class of static factory methods over
//   USP codegen models, parameterised with defaults (constitution Article I
//   §1.6.2). What a unit test calls to build the one object it is about.
// * `test_data/scenes/<feature>_scene_data.dart` — top-level finals holding whole
//   composed states, ready to hand to a provider override. What a golden, a
//   density test or a layout-gate cell pumps a real page with.

import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/page/_shared/models/wifi_band.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_settings_service.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/framework/preservable.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_advanced_feature_state.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_advanced_settings.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_advanced_status.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_network_ui_model.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_quick_setup_network.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_settings_settings.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_settings_status.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_settings_state.dart';

import '../wifi_settings_test_data.dart';

// ---------------------------------------------------------------------------
// Network models
// ---------------------------------------------------------------------------

final _main24 = WifiNetworkUIModel(
  ssidRowId: uspRowId('Device.WiFi.SSID.1.'),
  accessPointRowId: uspRowId('Device.WiFi.AccessPoint.1.'),
  radioRowId: uspRowId('Device.WiFi.Radio.1.'),
  ssid: 'HomeNetwork',
  enabled: true,
  ssidAdvertisementEnabled: true,
  supportedSecurityModes: const ['WPA2-Personal', 'WPA3-Personal', 'None'],
  securityMode: 'WPA2-Personal',
  keyPassphrase: '',
  isGuest: false,
  band: '2.4GHz',
  wifiBand: WifiBand.ghz2_4,
  channel: 6,
  channelBandwidth: '20MHz',
  autoChannelEnable: false,
  possibleChannels: const [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
  operatingStandards: 'b,g,n,ax',
  supportedStandards: 'b,g,n,ax',
  supportedBandwidths: const ['Auto', '20MHz', '40MHz'],
  availableChannelsPerBandwidth: const {
    'Auto': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
    '20MHz': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
    '40MHz': [1, 2, 3, 4, 5, 6, 7, 8, 9],
  },
  openSecurityModes: wifiOpenSecurityModes,
);

final _main5 = WifiNetworkUIModel(
  ssidRowId: uspRowId('Device.WiFi.SSID.2.'),
  accessPointRowId: uspRowId('Device.WiFi.AccessPoint.2.'),
  radioRowId: uspRowId('Device.WiFi.Radio.2.'),
  ssid: 'HomeNetwork',
  enabled: true,
  ssidAdvertisementEnabled: true,
  supportedSecurityModes: const ['WPA2-Personal', 'WPA3-Personal', 'None'],
  securityMode: 'WPA3-Personal',
  keyPassphrase: '',
  isGuest: false,
  band: '5GHz',
  wifiBand: WifiBand.ghz5,
  channel: 36,
  channelBandwidth: '80MHz',
  autoChannelEnable: true,
  possibleChannels: const [36, 40, 44, 48, 149, 153, 157, 161],
  operatingStandards: 'a,n,ac,ax',
  supportedStandards: 'a,n,ac,ax',
  supportedBandwidths: const ['Auto', '20MHz', '40MHz', '80MHz', '160MHz'],
  availableChannelsPerBandwidth: const {
    'Auto': [36, 40, 44, 48, 149, 153, 157, 161],
    '20MHz': [36, 40, 44, 48, 149, 153, 157, 161],
    '40MHz': [36, 44, 149, 157],
    '80MHz': [36, 149],
    '160MHz': [36],
  },
  openSecurityModes: wifiOpenSecurityModes,
);

final _guest24 = WifiNetworkUIModel(
  ssidRowId: uspRowId('Device.WiFi.SSID.3.'),
  accessPointRowId: uspRowId('Device.WiFi.AccessPoint.3.'),
  radioRowId: uspRowId('Device.WiFi.Radio.1.'),
  ssid: 'HomeNetwork-Guest',
  enabled: true,
  ssidAdvertisementEnabled: true,
  supportedSecurityModes: const ['WPA2-Personal', 'None'],
  securityMode: 'WPA2-Personal',
  keyPassphrase: '',
  isGuest: true,
  band: '2.4GHz',
  wifiBand: WifiBand.ghz2_4,
  channel: 6,
  channelBandwidth: '20MHz',
  autoChannelEnable: false,
  possibleChannels: const [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
  operatingStandards: 'b,g,n,ax',
  supportedStandards: 'b,g,n,ax',
  supportedBandwidths: const ['Auto', '20MHz', '40MHz'],
  openSecurityModes: wifiOpenSecurityModes,
);

final _guest5 = WifiNetworkUIModel(
  ssidRowId: uspRowId('Device.WiFi.SSID.4.'),
  accessPointRowId: uspRowId('Device.WiFi.AccessPoint.4.'),
  radioRowId: uspRowId('Device.WiFi.Radio.2.'),
  ssid: 'HomeNetwork-Guest',
  enabled: false,
  ssidAdvertisementEnabled: true,
  supportedSecurityModes: const ['WPA2-Personal', 'None'],
  securityMode: 'WPA2-Personal',
  keyPassphrase: '',
  isGuest: true,
  band: '5GHz',
  wifiBand: WifiBand.ghz5,
  channel: 36,
  channelBandwidth: '80MHz',
  autoChannelEnable: true,
  possibleChannels: const [36, 40, 44, 48, 149, 153, 157, 161],
  operatingStandards: 'a,n,ac,ax',
  supportedStandards: 'a,n,ac,ax',
  supportedBandwidths: const ['Auto', '20MHz', '40MHz', '80MHz', '160MHz'],
  openSecurityModes: wifiOpenSecurityModes,
);

final _testNetworks = [_main24, _main5, _guest24, _guest5];

// ---------------------------------------------------------------------------
// Quick Setup aggregates (status)
// ---------------------------------------------------------------------------

final _quickSetupMainAggregate = WifiQuickSetupNetwork(
  isGuest: false,
  ssid: 'HomeNetwork',
  securityMode: 'WPA2-Personal',
  keyPassphrase: '',
  supportedSecurityModes: const ['WPA2-Personal', 'WPA3-Personal', 'None'],
  ssidRows: [uspRowId('Device.WiFi.SSID.1.'), uspRowId('Device.WiFi.SSID.2.')],
  apRows: [
    uspRowId('Device.WiFi.AccessPoint.1.'),
    uspRowId('Device.WiFi.AccessPoint.2.')
  ],
  openSecurityModes: wifiOpenSecurityModes,
);

final _quickSetupGuestAggregate = WifiQuickSetupNetwork(
  isGuest: true,
  ssid: 'HomeNetwork-Guest',
  securityMode: 'WPA2-Personal',
  keyPassphrase: '',
  supportedSecurityModes: const ['WPA2-Personal', 'None'],
  ssidRows: [uspRowId('Device.WiFi.SSID.3.'), uspRowId('Device.WiFi.SSID.4.')],
  apRows: [
    uspRowId('Device.WiFi.AccessPoint.3.'),
    uspRowId('Device.WiFi.AccessPoint.4.')
  ],
  openSecurityModes: wifiOpenSecurityModes,
);

// ---------------------------------------------------------------------------
// WiFi Tab States
// ---------------------------------------------------------------------------

/// Quick Setup OFF — normal per-band network cards
final quickSetupOffState = UspWifiSettingsState(
  settings: Preservable(
    original: WifiSettingsSettings(
      networks: _testNetworks,
      quickSetupEnabled: false,
    ),
    current: WifiSettingsSettings(
      networks: _testNetworks,
      quickSetupEnabled: false,
    ),
  ),
  status: WifiSettingsStatus(
    quickSetupMainAggregate: _quickSetupMainAggregate,
    quickSetupGuestAggregate: _quickSetupGuestAggregate,
  ),
);

/// Quick Setup ON — Main + Guest aggregate cards
final quickSetupOnState = UspWifiSettingsState(
  settings: Preservable(
    original: WifiSettingsSettings(
      networks: _testNetworks,
      quickSetupEnabled: true,
      quickSetupMain: WifiQuickSetupSettings(
        isGuest: false,
        enabled: true,
        ssid: 'HomeNetwork',
        password: '',
        securityMode: 'WPA2-Personal',
        hasOpenNetwork: false,
        supportedSecurityModes: const [
          'WPA2-Personal',
          'WPA3-Personal',
          'None'
        ],
        openSecurityModes: wifiOpenSecurityModes,
      ),
      quickSetupGuest: WifiQuickSetupSettings(
        isGuest: true,
        enabled: false,
        ssid: 'HomeNetwork-Guest',
        password: '',
        securityMode: 'WPA2-Personal',
        hasOpenNetwork: false,
        supportedSecurityModes: const ['WPA2-Personal', 'None'],
        openSecurityModes: wifiOpenSecurityModes,
      ),
    ),
    current: WifiSettingsSettings(
      networks: _testNetworks,
      quickSetupEnabled: true,
      quickSetupMain: WifiQuickSetupSettings(
        isGuest: false,
        enabled: true,
        ssid: 'HomeNetwork',
        password: '',
        securityMode: 'WPA2-Personal',
        hasOpenNetwork: false,
        supportedSecurityModes: const [
          'WPA2-Personal',
          'WPA3-Personal',
          'None'
        ],
        openSecurityModes: wifiOpenSecurityModes,
      ),
      quickSetupGuest: WifiQuickSetupSettings(
        isGuest: true,
        enabled: false,
        ssid: 'HomeNetwork-Guest',
        password: '',
        securityMode: 'WPA2-Personal',
        hasOpenNetwork: false,
        supportedSecurityModes: const ['WPA2-Personal', 'None'],
        openSecurityModes: wifiOpenSecurityModes,
      ),
    ),
  ),
  status: WifiSettingsStatus(
    quickSetupMainAggregate: _quickSetupMainAggregate,
    quickSetupGuestAggregate: _quickSetupGuestAggregate,
  ),
);

/// Quick Setup ON with the main 5 GHz band open on the router (#1720). The
/// Main card still reads WPA2 — the first band's mode — but the open band has
/// no passphrase to keep, so a mode change asks for one.
final quickSetupOnMainBandOpenState = UspWifiSettingsState(
  settings: Preservable(
    original: _quickSetupMainBandOpen,
    current: _quickSetupMainBandOpen,
  ),
  status: quickSetupOnState.status,
);

final _quickSetupMainBandOpen = WifiSettingsSettings(
  networks: [
    _main24,
    _main5.copyWith(securityMode: 'None'),
    _guest24,
    _guest5,
  ],
  quickSetupEnabled: true,
  quickSetupMain: const WifiQuickSetupSettings(
    isGuest: false,
    enabled: true,
    ssid: 'HomeNetwork',
    password: '',
    securityMode: 'WPA2-Personal',
    hasOpenNetwork: true,
    supportedSecurityModes: ['WPA2-Personal', 'WPA3-Personal', 'None'],
    openSecurityModes: wifiOpenSecurityModes,
  ),
  quickSetupGuest: quickSetupOnState.settings.original.quickSetupGuest,
);

// ---------------------------------------------------------------------------
// Quick Setup on a tri-band router (#2086)
// ---------------------------------------------------------------------------

/// The 6 GHz main network of a tri-band router (M61 / M62): WPA3-Personal is
/// the only mode it offers (#2082).
final _main6 = WifiNetworkUIModel(
  ssidRowId: uspRowId('Device.WiFi.SSID.5.'),
  accessPointRowId: uspRowId('Device.WiFi.AccessPoint.5.'),
  radioRowId: uspRowId('Device.WiFi.Radio.3.'),
  ssid: 'HomeNetwork',
  enabled: true,
  ssidAdvertisementEnabled: true,
  supportedSecurityModes: const ['WPA3-Personal'],
  securityMode: 'WPA3-Personal',
  keyPassphrase: '',
  isGuest: false,
  band: '6GHz',
  wifiBand: WifiBand.ghz6,
  channel: 37,
  channelBandwidth: '160MHz',
  autoChannelEnable: true,
  possibleChannels: const [1, 5, 9, 13, 17, 21, 25, 29, 33, 37],
  operatingStandards: 'ax,be',
  supportedStandards: 'ax,be',
  openSecurityModes: wifiOpenSecurityModes,
);

UspWifiSettingsState _quickSetupMainOnly(
  List<WifiNetworkUIModel> networks,
  WifiQuickSetupSettings main,
  WifiQuickSetupNetwork aggregate,
) {
  // What the card notes for each mode on bands that do not take it is the
  // service's reading (#2189): take it from the real service, over these
  // networks, rather than restating its rule here.
  final notes = UspWifiSettingsService(_SceneUsp())
          .buildQuickSetupNetworks(networks)
          .main
          ?.writtenOnOtherBands ??
      const <String, String>{};
  final settings = WifiSettingsSettings(
    networks: networks,
    quickSetupEnabled: true,
    quickSetupMain: WifiQuickSetupSettings(
      isGuest: main.isGuest,
      enabled: main.enabled,
      ssid: main.ssid,
      password: main.password,
      securityMode: main.securityMode,
      hasOpenNetwork: main.hasOpenNetwork,
      supportedSecurityModes: main.supportedSecurityModes,
      openSecurityModes: main.openSecurityModes,
      writtenOnOtherBands: notes,
    ),
  );
  return UspWifiSettingsState(
    settings: Preservable(original: settings, current: settings),
    status: WifiSettingsStatus(quickSetupMainAggregate: aggregate),
  );
}

/// Quick Setup ON on a tri-band router, as read: 2.4 / 5 GHz on WPA2 and
/// 6 GHz on WPA3, which is what saving WPA2 writes. None is not offered, as
/// 6 GHz cannot be open.
final quickSetupOnTriBandState = _quickSetupMainOnly(
  [_main24, _main5.copyWith(securityMode: 'WPA2-Personal'), _main6],
  const WifiQuickSetupSettings(
    isGuest: false,
    enabled: true,
    ssid: 'HomeNetwork',
    password: '',
    securityMode: 'WPA2-Personal',
    hasOpenNetwork: false,
    supportedSecurityModes: ['WPA2-Personal', 'WPA3-Personal'],
    openSecurityModes: wifiOpenSecurityModes,
  ),
  WifiQuickSetupNetwork(
    isGuest: false,
    ssid: 'HomeNetwork',
    securityMode: 'WPA2-Personal',
    keyPassphrase: '',
    supportedSecurityModes: const ['WPA2-Personal', 'WPA3-Personal'],
    ssidRows: [
      uspRowId('Device.WiFi.SSID.1.'),
      uspRowId('Device.WiFi.SSID.2.'),
      uspRowId('Device.WiFi.SSID.5.'),
    ],
    apRows: [
      uspRowId('Device.WiFi.AccessPoint.1.'),
      uspRowId('Device.WiFi.AccessPoint.2.'),
      uspRowId('Device.WiFi.AccessPoint.5.'),
    ],
    openSecurityModes: wifiOpenSecurityModes,
  ),
);

/// Quick Setup ON over a tri-band router whose bands differ: 6 GHz renamed on
/// its own (seen on M62, #2081) and 2.4 / 5 GHz on WPA2 / WPA3, which no one
/// choice writes. Neither a name nor a mode stands for the group.
final quickSetupOnTriBandDifferState = _quickSetupMainOnly(
  [_main24, _main5, _main6.copyWith(ssid: 'HomeNetwork-6G')],
  const WifiQuickSetupSettings(
    isGuest: false,
    enabled: true,
    ssid: '',
    password: '',
    securityMode: '',
    hasOpenNetwork: false,
    supportedSecurityModes: ['WPA2-Personal', 'WPA3-Personal'],
    openSecurityModes: wifiOpenSecurityModes,
  ),
  WifiQuickSetupNetwork(
    isGuest: false,
    ssid: '',
    securityMode: '',
    keyPassphrase: '',
    supportedSecurityModes: const ['WPA2-Personal', 'WPA3-Personal'],
    ssidRows: [
      uspRowId('Device.WiFi.SSID.1.'),
      uspRowId('Device.WiFi.SSID.2.'),
      uspRowId('Device.WiFi.SSID.5.'),
    ],
    apRows: [
      uspRowId('Device.WiFi.AccessPoint.1.'),
      uspRowId('Device.WiFi.AccessPoint.2.'),
      uspRowId('Device.WiFi.AccessPoint.5.'),
    ],
    openSecurityModes: wifiOpenSecurityModes,
  ),
);

/// Quick Setup ON over a tri-band router whose 2.4 / 5 GHz main bands are open
/// (set per band) and 6 GHz is on WPA3. No one mode stands for the group, and
/// None is not offered: 6 GHz cannot be open (#2086).
final quickSetupOnTriBandOpenBandsState = _quickSetupMainOnly(
  [
    _main24.copyWith(securityMode: 'None'),
    _main5.copyWith(securityMode: 'None'),
    _main6,
  ],
  const WifiQuickSetupSettings(
    isGuest: false,
    enabled: true,
    ssid: 'HomeNetwork',
    password: '',
    securityMode: '',
    hasOpenNetwork: true,
    supportedSecurityModes: ['WPA2-Personal', 'WPA3-Personal'],
    openSecurityModes: wifiOpenSecurityModes,
  ),
  WifiQuickSetupNetwork(
    isGuest: false,
    ssid: 'HomeNetwork',
    securityMode: '',
    keyPassphrase: '',
    supportedSecurityModes: const ['WPA2-Personal', 'WPA3-Personal'],
    ssidRows: [
      uspRowId('Device.WiFi.SSID.1.'),
      uspRowId('Device.WiFi.SSID.2.'),
      uspRowId('Device.WiFi.SSID.5.'),
    ],
    apRows: [
      uspRowId('Device.WiFi.AccessPoint.1.'),
      uspRowId('Device.WiFi.AccessPoint.2.'),
      uspRowId('Device.WiFi.AccessPoint.5.'),
    ],
    openSecurityModes: wifiOpenSecurityModes,
  ),
);

/// Dirty state — SSID changed, showing Save/Cancel bottom bar
final editDirtyState = UspWifiSettingsState(
  settings: Preservable(
    original: WifiSettingsSettings(
      networks: _testNetworks,
      quickSetupEnabled: false,
    ),
    current: WifiSettingsSettings(
      networks: [
        _main24.copyWith(ssid: 'MyNewNetwork'),
        _main5.copyWith(ssid: 'MyNewNetwork-5G'),
        _guest24,
        _guest5,
      ],
      quickSetupEnabled: false,
    ),
  ),
  status: WifiSettingsStatus(
    quickSetupMainAggregate: _quickSetupMainAggregate,
    quickSetupGuestAggregate: _quickSetupGuestAggregate,
  ),
);

// ---------------------------------------------------------------------------
// Advanced Tab States
// ---------------------------------------------------------------------------

/// DFS enabled on the 5 GHz radio, and MLO switched on (#1692). The map holds
/// the 5 GHz radio only: the DFS switch is that radio's 802.11h (#1973).
///
/// MLO on is half of the MLO card's widest state; the other half is the
/// `Inactive` status, which is L1's — `wifiSettingsOverrides` defaults it to
/// that. Together they draw the status badge beside the switch and FW's hint
/// under the description, which is what the bench read with MLO on over WPA2
/// bands (FW 2.0.3.26101472, 2026-10-15), so the gate sweeps the card at its
/// longest.
final advancedDfsOnState = WifiAdvancedFeatureState(
  settings: Preservable(
    original: WifiAdvancedSettings(
      ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.2.'): true},
      mloEnabled: true,
    ),
    current: WifiAdvancedSettings(
      ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.2.'): true},
      mloEnabled: true,
    ),
  ),
  status: const WifiAdvancedStatus(),
);

/// DFS disabled on the 5 GHz radio
final advancedDfsOffState = WifiAdvancedFeatureState(
  settings: Preservable(
    original: WifiAdvancedSettings(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.2.'): false}),
    current: WifiAdvancedSettings(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.2.'): false}),
  ),
  status: const WifiAdvancedStatus(),
);

/// Advanced tab dirty — DFS was off, user toggled on
final advancedDirtyState = WifiAdvancedFeatureState(
  settings: Preservable(
    original: WifiAdvancedSettings(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.2.'): false}),
    current: WifiAdvancedSettings(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.2.'): true}),
  ),
  status: const WifiAdvancedStatus(),
);

// ---------------------------------------------------------------------------
// Default (non-dirty) advanced state used as companion for WiFi tab tests
// ---------------------------------------------------------------------------

final defaultAdvancedState = advancedDfsOnState;

// ---------------------------------------------------------------------------
// The router's radios (wifiDataProvider, L1)
// ---------------------------------------------------------------------------

/// A tri-band router's radios (M61 / M62): 2.4, 5 and 6 GHz. The Advanced
/// tab reads which bands there are from them, and with a 6 GHz radio its MLO
/// Inactive hint is the longer string that names 6 GHz too (#2085), so this
/// is the widest state for that tab.
final triBandRadioModels = [
  ...WifiSettingsTestData.createRadioUIModels(),
  WifiSettingsTestData.createRadioUIModel(
      instancePath: 'Device.WiFi.Radio.3.', band: '6GHz'),
];

/// The service above is only asked a reading of networks it already has; it
/// never sends anything.
class _SceneUsp extends Mock implements UspClient {}
