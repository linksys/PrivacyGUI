import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/core/utils/wifi_channel.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';
import 'package:privacy_gui/page/_shared/models/wifi_band.dart';

/// Presentation Layer Model for a WiFi radio with its access points.
class WifiRadioUIModel extends Equatable with DiagnosticLoggable {
  /// Which radio this is: what a channel write hands back to the service.
  final RowId rowId;
  final String band; // "2.4GHz", "5GHz", "6GHz"

  /// The band, for every decision a page makes on it: set by the service from
  /// what the router reports (#2189). [band] is what to show. Not part of
  /// equality: it follows [band].
  final WifiBand wifiBand;
  final bool enable;
  final int transmitPower; // -1 means max
  final int maxBitRate; // Mbps

  /// The configured channel (`Device.WiFi.Radio.{i}.Channel`): what the
  /// channel dialog selects and returns, and what a save's read-back compares
  /// with the value written. On FL-WRT 2.0 a fixed channel keeps this value
  /// when hostapd's 20/40 MHz coexistence check moves the radio, so it is not
  /// the channel the radio is on; that is [channelInUse].
  final int channel;

  /// The channel the radio is on (`Device.WiFi.Radio.{i}.ChannelsInUse`, read
  /// from the driver), or null when that is unknown (#1782). Every place that
  /// shows the channel a radio is on prints this, never [channel], and an
  /// unknown one is shown as unknown rather than as 0 or as [channel].
  final int? channelInUse;
  final bool autoChannelEnable;
  final String channelBandwidth;
  final String supportedStandards;

  /// How much of the channel's airtime is in use, as DataElements reports it
  /// for this radio (`Device.WiFi.DataElements.Network.Device.{i}.Radio.{j}.`
  /// `Utilization`): 0–255, where 255 is 100 %, this radio's own traffic and
  /// its neighbours' alike. Null when it is unknown — no DataElements radio
  /// carries this radio's MAC, or the read failed — and an unknown one is
  /// shown as unknown, never as 0 (#1295).
  final int? utilization;

  /// Manually-selectable channels for this radio's band, sorted ascending.
  ///
  /// Sourced from `Device.WiFi.Radio.{i}.PossibleChannels` during the
  /// dashboard data fetch ([UspWifiDataService.fetch]), so the edit-channel
  /// dialog can render its dropdown synchronously with no per-dialog fetch.
  /// Empty when the band exposes no manual channels.
  ///
  /// NOTE: this list is RAW — it is NOT DFS-filtered. On the dashboard path,
  /// DFS (IEEE 802.11h) channels are hidden at display time in
  /// [WifiChannelDialog] via `filterDfsChannels` keyed off [isDfsEnabled]. (The
  /// WiFi Settings path pre-filters instead, in
  /// `UspWifiSettingsService.buildWifiNetworks`, before building bandwidth
  /// maps.) Any new consumer needing DFS-off filtering must call
  /// `filterDfsChannels` itself.
  final List<int> possibleChannels;

  /// Per-radio DFS (IEEE 802.11h) enabled state, from
  /// `Device.WiFi.Radio.{i}.IEEE80211hEnabled`. When false, 5 GHz DFS channels
  /// must be hidden from the channel dropdown.
  final bool isDfsEnabled;

  /// Access points grouped under this radio.
  final List<WifiAccessPointUIModel> accessPoints;

  /// When the router last checked this radio's channel on its schedule
  /// (`Device.WiFi.Radio.{i}.X_LINKSYS_AutoChannelCheckTime`,
  /// linksys/FWDEV#324), or null before its first check or when the router
  /// does not say. FL-WRT 2.0 checks every enabled radio with
  /// [autoChannelEnable] on, every 5 days at 02:00 router time. A radio on a
  /// fixed channel keeps the record of its last check from before, so this is
  /// only meaningful while [autoChannelEnable] is on (#2010).
  final DateTime? autoChannelCheckTime;

  /// What that check did (`X_LINKSYS_AutoChannelCheckResult`), or null when
  /// the router does not say.
  final AutoChannelCheckResult? autoChannelCheckResult;

  /// Why the radio is on its channel (`ChannelLastSelectionReason`), or null
  /// when the router does not say. It changes only when the channel does: a
  /// check that keeps the channel leaves it alone.
  final ChannelSelectionReason? channelSelectionReason;

  /// When the radio's primary channel last changed, by this device's clock at
  /// the read (the read's time minus `ChannelLastChange`), or null when the
  /// router does not say. After a reboot FL-WRT 2.0 counts from the reboot.
  final DateTime? channelLastChangedAt;

  const WifiRadioUIModel({
    required this.rowId,
    required this.band,
    this.wifiBand = WifiBand.unknown,
    required this.enable,
    required this.transmitPower,
    required this.maxBitRate,
    required this.channel,
    required this.channelInUse,
    required this.autoChannelEnable,
    required this.channelBandwidth,
    required this.supportedStandards,
    this.utilization,
    this.possibleChannels = const [],
    this.isDfsEnabled = false,
    this.accessPoints = const [],
    this.autoChannelCheckTime,
    this.autoChannelCheckResult,
    this.channelSelectionReason,
    this.channelLastChangedAt,
  });

  /// Tx power display: "Max" if -1, otherwise "X%".
  int get txPowerPercent =>
      transmitPower == -1 ? 100 : transmitPower.clamp(0, 100);

  String get txPowerDisplay => transmitPower == -1 ? 'Max' : '$txPowerPercent%';

  /// The channel the radio is on: "6 (Auto)" or "6", and "--" in place of the
  /// number when [channelInUse] is unknown.
  String get channelInUseDisplay =>
      '${channelInUse ?? '--'}${autoChannelEnable ? ' (Auto)' : ''}';

  /// [utilization] as a whole percent of the channel's airtime, or null when
  /// it is unknown.
  int? get utilizationPercent => utilizationToPercent(utilization);

  /// This radio with [utilization] replaced — null makes it unknown — and
  /// everything else as it was: the Channels tab's refresh re-reads only that
  /// (#1295).
  WifiRadioUIModel withUtilization(int? utilization) => WifiRadioUIModel(
        rowId: rowId,
        band: band,
        wifiBand: wifiBand,
        enable: enable,
        transmitPower: transmitPower,
        maxBitRate: maxBitRate,
        channel: channel,
        channelInUse: channelInUse,
        autoChannelEnable: autoChannelEnable,
        channelBandwidth: channelBandwidth,
        supportedStandards: supportedStandards,
        utilization: utilization,
        possibleChannels: possibleChannels,
        isDfsEnabled: isDfsEnabled,
        accessPoints: accessPoints,
        autoChannelCheckTime: autoChannelCheckTime,
        autoChannelCheckResult: autoChannelCheckResult,
        channelSelectionReason: channelSelectionReason,
        channelLastChangedAt: channelLastChangedAt,
      );

  /// Bit rate normalized to 0–100 scale based on band max.
  double get bitRateNormalized {
    final maxForBand = switch (wifiBand) {
      WifiBand.ghz6 => 9600,
      WifiBand.ghz5 => 4800,
      WifiBand.ghz2_4 || WifiBand.unknown => 600,
    };
    return (maxBitRate / maxForBand * 100).clamp(0, 100).toDouble();
  }

  /// True only for a 5 GHz DFS channel ([dfsChannels5GHz]).
  bool isDfsChannel(int channel) =>
      wifiBand == WifiBand.ghz5 && dfsChannels5GHz.contains(channel);

  /// The channels a user can pick: [possibleChannels], less the DFS ones while
  /// DFS is off. The firmware leaves them in `PossibleChannels` regardless.
  List<int> get selectableChannels => isDfsEnabled
      ? possibleChannels
      : [
          for (final channel in possibleChannels)
            if (!isDfsChannel(channel)) channel,
        ];

  @override
  String get diagnosticName => 'WifiRadioUIModel';

  @override
  Map<String, Object?> get namedProps => {
        'instancePath': rowId,
        'band': band,
        'enable': enable,
        'transmitPower': transmitPower,
        'maxBitRate': maxBitRate,
        'channel': channel,
        'channelInUse': channelInUse,
        'autoChannelEnable': autoChannelEnable,
        'channelBandwidth': channelBandwidth,
        'supportedStandards': supportedStandards,
        'utilization': utilization,
        'possibleChannels': possibleChannels,
        'isDfsEnabled': isDfsEnabled,
        'accessPoints': accessPoints,
        'autoChannelCheckTime': autoChannelCheckTime,
        'autoChannelCheckResult': autoChannelCheckResult,
        'channelSelectionReason': channelSelectionReason,
        'channelLastChangedAt': channelLastChangedAt,
      };
}

/// The outcome of the router's last scheduled channel check on a radio
/// (`Device.WiFi.Radio.{i}.X_LINKSYS_AutoChannelCheckResult`,
/// linksys/FWDEV#324).
enum AutoChannelCheckResult {
  /// `None`: the radio has not been checked yet.
  none,

  /// `Changed`: the check moved the radio to another primary channel.
  changed,

  /// `Kept`: the check left the radio on the same primary channel.
  kept,

  /// `Failed`: the check could not run or finish.
  failed;

  /// The value the router reports, or null for one it should not.
  static AutoChannelCheckResult? fromWire(String? value) => switch (value) {
        'None' => none,
        'Changed' => changed,
        'Kept' => kept,
        'Failed' => failed,
        _ => null,
      };
}

/// Why a radio is on its channel (`Device.WiFi.Radio.{i}.`
/// `ChannelLastSelectionReason`, TR-181).
enum ChannelSelectionReason {
  /// `Manual`: a fixed channel.
  manual,

  /// `Auto_Startup`: picked by the automatic selection when the radio started.
  autoStartup,

  /// `Auto_User`: picked by an automatic selection the user started.
  autoUser,

  /// `Auto_Refresh`: moved by the scheduled check.
  autoRefresh,

  /// `Auto_Dynamic`: moved by the automatic selection on its own.
  autoDynamic,

  /// `Auto_DFS`: moved away after a radar detection, also on a fixed channel.
  autoDfs,

  /// `Unknown`, or a value TR-181 does not define.
  unknown;

  /// The value the router reports; one TR-181 does not define is [unknown].
  static ChannelSelectionReason? fromWire(String? value) => switch (value) {
        null => null,
        'Manual' => manual,
        'Auto_Startup' => autoStartup,
        'Auto_User' => autoUser,
        'Auto_Refresh' => autoRefresh,
        'Auto_Dynamic' => autoDynamic,
        'Auto_DFS' => autoDfs,
        _ => unknown,
      };
}

/// Presentation Layer Model for a WiFi access point.
class WifiAccessPointUIModel extends Equatable with DiagnosticLoggable {
  final bool enable;
  final String ssidName; // Resolved from SSID reference
  final String securityMode;
  final String encryptionMode;
  final bool isGuest;

  /// Which access point this is, or null when the service has none for it.
  /// Needed by the Dashboard per-network toggle to turn the access point on
  /// or off.
  final RowId? accessPointRowId;

  /// Which SSID this access point serves, or null when the service has none
  /// for it. Needed by the Dashboard per-network toggle to turn the SSID on or
  /// off.
  final RowId? ssidRowId;

  const WifiAccessPointUIModel({
    required this.enable,
    required this.ssidName,
    required this.securityMode,
    required this.encryptionMode,
    this.isGuest = false,
    this.accessPointRowId,
    this.ssidRowId,
  });

  @override
  String get diagnosticName => 'WifiAccessPointUIModel';

  @override
  Map<String, Object?> get namedProps => {
        'enable': enable,
        'ssidName': ssidName,
        'securityMode': securityMode,
        'encryptionMode': encryptionMode,
        'isGuest': isGuest,
        'accessPointInstancePath': accessPointRowId,
        'ssidInstancePath': ssidRowId,
      };
}
