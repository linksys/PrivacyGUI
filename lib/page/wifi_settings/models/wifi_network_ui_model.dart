import 'package:equatable/equatable.dart';
import 'package:privacy_gui/page/_shared/models/wifi_band.dart';
import 'package:privacy_gui/core/data/row_id.dart';

/// UI model representing a single WiFi network (SSID + AccessPoint + Radio combined).
///
/// Created by [UspWifiSettingsService] by cross-referencing:
///   - Device.WiFi.SSID.{i}          → ssid, enable, ssidAdvertisementEnabled
///   - Device.WiFi.AccessPoint.{i}   → securityMode, keyPassphrase
///   - Device.WiFi.Radio.{i}         → band, channel, channelBandwidth, autoChannelEnable
class WifiNetworkUIModel extends Equatable {
  /// Which SSID this network is: how the page names it to the provider, and
  /// what a save hands back to the service.
  final RowId ssidRowId;

  /// The AccessPoint serving the SSID, or null when the router has none for
  /// it — then the security fields are not saved.
  final RowId? accessPointRowId;

  /// The radio the SSID is on, or null when the router has none for it —
  /// then the radio fields are not saved.
  final RowId? radioRowId;

  final String ssid;
  final bool enabled;
  final bool ssidAdvertisementEnabled;

  /// Security modes supported by this AP (from Security.ModesSupported).
  /// Used to populate the security mode dropdown.
  final List<String> supportedSecurityModes;

  /// Security mode string (e.g. "WPA2-Personal", "WPA3-Personal", "None")
  final String securityMode;

  /// The mode tokens that need no passphrase, as the service names them
  /// (`wifiOpenSecurityModes`): [isOpenSecurity] asks this set, so the model
  /// never compares a TR-181 token itself (#2189). Not part of equality: it
  /// is the service's, the same for every network.
  final Set<String> openSecurityModes;

  /// Passphrase — empty string if open security
  final String keyPassphrase;

  /// Whether this network is a guest network.
  ///
  /// Detected via per-radio SSID instance ordering: for each radio, the
  /// lowest-index SSID is Main, all subsequent are Guest.
  final bool isGuest;

  /// Frequency band (e.g. "2.4GHz", "5GHz", "6GHz")
  final String band;

  /// The band, for every decision a page makes on it: set by the service from
  /// what the router reports (#2189). [band] is what to show for a band the
  /// app does not name. Not part of equality: it follows [band].
  final WifiBand wifiBand;

  /// Current channel number (0 = auto)
  final int channel;

  /// Channel bandwidth (e.g. "Auto", "20MHz", "40MHz", "80MHz", "160MHz")
  final String channelBandwidth;

  /// Whether automatic channel selection is enabled
  final bool autoChannelEnable;

  /// Available channel numbers from Device.WiFi.Radio.{i}.PossibleChannels.
  /// Empty list means the router did not return this data.
  final List<int> possibleChannels;

  /// Currently active WiFi standards (Device.WiFi.Radio.{i}.OperatingStandards).
  /// e.g. "a,n,ac,ax" — writable.
  final String operatingStandards;

  /// All standards this radio supports (Device.WiFi.Radio.{i}.SupportedStandards).
  /// e.g. "a,n,ac,ax" — read-only, used to derive available options.
  final String supportedStandards;

  /// Supported channel bandwidths from Device.WiFi.Radio.{i}.SupportedOperatingChannelBandwidths.
  /// e.g. ['Auto', '20MHz', '40MHz', '80MHz']. Empty list = firmware didn't provide data.
  /// Named as OperatingChannelBandwidth takes them: `320MHz-1` / `320MHz-2`
  /// are one entry, `320MHz` (see `settableBandwidth`).
  final List<String> supportedBandwidths;

  /// Channels available for each bandwidth, computed from possibleChannels
  /// using IEEE 802.11 bonding rules.
  /// Key = bandwidth string ("Auto", "20MHz", "40MHz", etc.)
  /// Value = sorted list of valid primary channel numbers.
  /// Empty map = bonding data not computed (fallback to possibleChannels).
  final Map<String, List<int>> availableChannelsPerBandwidth;

  const WifiNetworkUIModel({
    required this.ssidRowId,
    this.accessPointRowId,
    this.radioRowId,
    required this.ssid,
    required this.enabled,
    required this.ssidAdvertisementEnabled,
    required this.supportedSecurityModes,
    required this.securityMode,
    this.openSecurityModes = const {},
    required this.keyPassphrase,
    required this.isGuest,
    required this.band,
    this.wifiBand = WifiBand.unknown,
    required this.channel,
    required this.channelBandwidth,
    required this.autoChannelEnable,
    required this.possibleChannels,
    required this.operatingStandards,
    required this.supportedStandards,
    this.supportedBandwidths = const [],
    this.availableChannelsPerBandwidth = const {},
  });

  /// Display name for the band tab/header
  String get bandDisplayName {
    return wifiBand.label ?? (band.isNotEmpty ? band : 'Unknown');
  }

  /// True if this network uses an open (no password) security mode, or none.
  bool get isOpenSecurity =>
      securityMode.isEmpty || openSecurityModes.contains(securityMode);

  /// Channel display string ("Auto" if autoChannelEnable, else the channel number)
  String get channelDisplay => autoChannelEnable ? 'Auto' : channel.toString();

  WifiNetworkUIModel copyWith({
    RowId? ssidRowId,
    RowId? accessPointRowId,
    RowId? radioRowId,
    String? ssid,
    bool? enabled,
    bool? ssidAdvertisementEnabled,
    List<String>? supportedSecurityModes,
    String? securityMode,
    String? keyPassphrase,
    bool? isGuest,
    String? band,
    WifiBand? wifiBand,
    int? channel,
    String? channelBandwidth,
    bool? autoChannelEnable,
    List<int>? possibleChannels,
    String? operatingStandards,
    String? supportedStandards,
    List<String>? supportedBandwidths,
    Map<String, List<int>>? availableChannelsPerBandwidth,
  }) {
    return WifiNetworkUIModel(
      ssidRowId: ssidRowId ?? this.ssidRowId,
      accessPointRowId: accessPointRowId ?? this.accessPointRowId,
      radioRowId: radioRowId ?? this.radioRowId,
      ssid: ssid ?? this.ssid,
      enabled: enabled ?? this.enabled,
      ssidAdvertisementEnabled:
          ssidAdvertisementEnabled ?? this.ssidAdvertisementEnabled,
      supportedSecurityModes:
          supportedSecurityModes ?? this.supportedSecurityModes,
      securityMode: securityMode ?? this.securityMode,
      openSecurityModes: openSecurityModes,
      keyPassphrase: keyPassphrase ?? this.keyPassphrase,
      isGuest: isGuest ?? this.isGuest,
      band: band ?? this.band,
      wifiBand: wifiBand ?? this.wifiBand,
      channel: channel ?? this.channel,
      channelBandwidth: channelBandwidth ?? this.channelBandwidth,
      autoChannelEnable: autoChannelEnable ?? this.autoChannelEnable,
      possibleChannels: possibleChannels ?? this.possibleChannels,
      operatingStandards: operatingStandards ?? this.operatingStandards,
      supportedStandards: supportedStandards ?? this.supportedStandards,
      supportedBandwidths: supportedBandwidths ?? this.supportedBandwidths,
      availableChannelsPerBandwidth:
          availableChannelsPerBandwidth ?? this.availableChannelsPerBandwidth,
    );
  }

  @override
  List<Object?> get props => [
        ssidRowId,
        accessPointRowId,
        radioRowId,
        ssid,
        enabled,
        ssidAdvertisementEnabled,
        supportedSecurityModes,
        securityMode,
        keyPassphrase,
        isGuest,
        band,
        channel,
        channelBandwidth,
        autoChannelEnable,
        possibleChannels,
        operatingStandards,
        supportedStandards,
        supportedBandwidths,
        availableChannelsPerBandwidth,
      ];
}
