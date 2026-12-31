import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/utils/wifi.dart';
import 'package:privacy_gui/core/utils/wifi_channel.dart';
import 'package:privacy_gui/page/_shared/models/wifi_radio_ui_model.dart';

import 'package:privacy_gui/page/_shared/utils/mesh_backhaul_link.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/device_score.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_probe_ui_models.dart';
import 'diagnostic_state.dart';

/// Severity level of a diagnostic result.
enum DiagnosticSeverity {
  /// Everything is working correctly.
  ok,

  /// Minor issue or warning.
  warning,

  /// Critical issue that likely causes the problem.
  error,

  /// Diagnostic step was skipped or not applicable.
  skipped,
}

/// Result of a single diagnostic step UI model.
class DiagnosticStepUIModel extends Equatable {
  /// Which step this result is for.
  final DiagnosticStep step;

  /// Severity of the result.
  final DiagnosticSeverity severity;

  /// Localization key for the result title.
  final String titleKey;

  /// Localization key for the result description.
  final String descriptionKey;

  /// Raw data from the diagnostic (for debugging/display).
  final Map<String, dynamic> rawData;

  const DiagnosticStepUIModel({
    required this.step,
    required this.severity,
    required this.titleKey,
    required this.descriptionKey,
    this.rawData = const {},
  });

  bool get isOk => severity == DiagnosticSeverity.ok;
  bool get isWarning => severity == DiagnosticSeverity.warning;
  bool get isError => severity == DiagnosticSeverity.error;
  bool get isSkipped => severity == DiagnosticSeverity.skipped;

  DiagnosticStepUIModel copyWith({
    DiagnosticStep? step,
    DiagnosticSeverity? severity,
    String? titleKey,
    String? descriptionKey,
    Map<String, dynamic>? rawData,
  }) {
    return DiagnosticStepUIModel(
      step: step ?? this.step,
      severity: severity ?? this.severity,
      titleKey: titleKey ?? this.titleKey,
      descriptionKey: descriptionKey ?? this.descriptionKey,
      rawData: rawData ?? this.rawData,
    );
  }

  @override
  List<Object?> get props => [
        step,
        severity,
        titleKey,
        descriptionKey,
        rawData,
      ];
}

/// WAN status check result UI model.
class WanStatusCheckUIModel extends DiagnosticStepUIModel {
  /// `Up` or `Down`, for the report. Whether the WAN is up is [isUp].
  final String status;
  final String ipAddress;
  final String addressingType;

  /// Whether the WAN is up, as the probe found it (#2189).
  final bool isUp;

  WanStatusCheckUIModel({
    required this.status,
    required this.ipAddress,
    required this.addressingType,
    this.isUp = false,
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: DiagnosticStep.checkingWanStatus,
          rawData: {
            'status': status,
            'ipAddress': ipAddress,
            'addressingType': addressingType,
          },
        );

  bool get hasIp => ipAddress.isNotEmpty;
}

/// Ping check result UI model.
class PingCheckUIModel extends DiagnosticStepUIModel {
  final String host;
  final int successCount;
  final int failureCount;
  final int avgResponseTime;

  PingCheckUIModel({
    required DiagnosticStep step,
    required this.host,
    required this.successCount,
    required this.failureCount,
    required this.avgResponseTime,
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: step,
          rawData: {
            'host': host,
            'successCount': successCount,
            'failureCount': failureCount,
            'avgResponseTime': avgResponseTime,
          },
        );

  int get totalCount => successCount + failureCount;
  double get successRate =>
      totalCount > 0 ? successCount / totalCount * 100 : 0;
  bool get allFailed => successCount == 0 && failureCount > 0;
  bool get allSucceeded => failureCount == 0 && successCount > 0;
}

/// WiFi signal check result UI model with per-radio breakdown.
///
/// `rssi` is the weighted average RSSI across all active wireless clients
/// (so a single number summarizes overall coverage). `radios` provides the
/// per-radio detail used by the result UI.
class WifiSignalCheckUIModel extends DiagnosticStepUIModel {
  final int rssi;

  /// The configured channel of the summary radio; see [channelInUse].
  final int channel;

  /// The channel the summary radio is on, or null when unknown (#1782). The
  /// result shows this one.
  final int? channelInUse;
  final String band;
  final int connectedDevices;
  final List<RadioSignalStatsUIModel> radios;

  WifiSignalCheckUIModel({
    required this.rssi,
    required this.channel,
    required this.channelInUse,
    required this.band,
    required this.connectedDevices,
    this.radios = const [],
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: DiagnosticStep.checkingWifiSignal,
          rawData: {
            'rssi': rssi,
            'channel': channel,
            'channelInUse': channelInUse,
            'band': band,
            'connectedDevices': connectedDevices,
            'radios': radios
                .map((r) => {
                      'isResolved': r.isResolved,
                      'band': r.band,
                      'channel': r.channel,
                      'channelInUse': r.channelInUse,
                      'clientCount': r.clientCount,
                      'averageRssi': r.averageRssi,
                      'minRssi': r.minRssi,
                    })
                .toList(),
          },
        );

  bool get isWeakSignal => connectedDevices > 0 && rssi < rssiGood;
  bool get isMediumSignal => rssi >= rssiGood && rssi < rssiExcellent;
  bool get isStrongSignal => rssi >= rssiExcellent;
  bool get hasPerRadio => radios.isNotEmpty;
}

/// DHCP pool capacity / usage check result UI model.
class DhcpPoolCheckUIModel extends DiagnosticStepUIModel {
  final bool dhcpEnabled;
  final String minAddress;
  final String maxAddress;
  final int capacity;
  final int usedLeases;
  final int totalLeases;

  DhcpPoolCheckUIModel({
    required this.dhcpEnabled,
    required this.minAddress,
    required this.maxAddress,
    required this.capacity,
    required this.usedLeases,
    required this.totalLeases,
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: DiagnosticStep.checkingDhcpPool,
          rawData: {
            'dhcpEnabled': dhcpEnabled,
            'minAddress': minAddress,
            'maxAddress': maxAddress,
            'capacity': capacity,
            'usedLeases': usedLeases,
            'totalLeases': totalLeases,
          },
        );

  /// Fraction of pool used (0.0–1.0). Returns 0 when capacity is unknown.
  double get usageRatio => capacity > 0 ? usedLeases / capacity : 0;

  bool get isExhausted => capacity > 0 && usedLeases >= capacity;
  bool get isNearCapacity => usageRatio >= 0.9;
  bool get capacityUnknown => capacity == 0;
}

/// Connected devices check result UI model.
class ConnectedDevicesCheckUIModel extends DiagnosticStepUIModel {
  final int totalDevices;
  final int activeDevices;
  final List<String> highBandwidthDevices;

  ConnectedDevicesCheckUIModel({
    required this.totalDevices,
    required this.activeDevices,
    required this.highBandwidthDevices,
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: DiagnosticStep.checkingConnectedDevices,
          rawData: {
            'totalDevices': totalDevices,
            'activeDevices': activeDevices,
            'highBandwidthDevices': highBandwidthDevices,
          },
        );

  bool get hasManyDevices => totalDevices > 20;
  bool get hasHighBandwidthDevices => highBandwidthDevices.isNotEmpty;
}

/// Traceroute check result UI model with hop details.
class TracerouteCheckUIModel extends DiagnosticStepUIModel {
  final List<TracerouteHopUIModel> hops;
  final String targetHost;

  TracerouteCheckUIModel({
    required this.hops,
    required this.targetHost,
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: DiagnosticStep.runningTraceroute,
          rawData: {
            'hopCount': hops.length,
            'slowHopCount': hops.where((h) => h.avgRoundTrip > 200).length,
            'targetHost': targetHost,
          },
        );

  List<TracerouteHopUIModel> get slowHops =>
      hops.where((h) => h.avgRoundTrip > 200).toList();
}

/// Individual hop info UI model for traceroute display.
class TracerouteHopUIModel {
  final int hopNumber;
  final String host;
  final String hostAddress;
  final int avgRoundTrip;

  const TracerouteHopUIModel({
    required this.hopNumber,
    required this.host,
    required this.hostAddress,
    required this.avgRoundTrip,
  });

  bool get isSlow => avgRoundTrip > 200;
  bool get isUnreachable => hostAddress.isEmpty || avgRoundTrip == 0;
}

/// Device issues check result UI model (Flow 2).
class DeviceIssuesCheckUIModel extends DiagnosticStepUIModel {
  final int totalDevices;
  final int devicesWithIssues;
  final List<String> weakSignalDevices;
  final List<String> lowDataRateDevices;
  final List<DeviceScoreUIModel> deviceScores;

  DeviceIssuesCheckUIModel({
    required this.totalDevices,
    required this.devicesWithIssues,
    required this.weakSignalDevices,
    required this.lowDataRateDevices,
    required this.deviceScores,
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: DiagnosticStep.checkingConnectedDevices,
          rawData: {
            'totalDevices': totalDevices,
            'devicesWithIssues': devicesWithIssues,
            'weakSignalDevices': weakSignalDevices,
            'lowDataRateDevices': lowDataRateDevices,
          },
        );

  bool get hasIssues => devicesWithIssues > 0;
}

/// WiFi coverage check result UI model (Flow 3).
class WifiCoverageCheckUIModel extends DiagnosticStepUIModel {
  final int totalWirelessDevices;
  final List<String> weakSignalDevices;
  final int averageSignalStrength;
  final List<WiFiRadioUIModel> radios;

  WifiCoverageCheckUIModel({
    required this.totalWirelessDevices,
    required this.weakSignalDevices,
    required this.averageSignalStrength,
    required this.radios,
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: DiagnosticStep.checkingWifiSignal,
          rawData: {
            'totalWirelessDevices': totalWirelessDevices,
            'weakSignalDevices': weakSignalDevices,
            'averageSignalStrength': averageSignalStrength,
          },
        );

  bool get hasWeakSignalDevices => weakSignalDevices.isNotEmpty;
}

/// How busy the channel one radio is on is, for
/// [ChannelCongestionCheckUIModel].
class ChannelCongestionRadioUIModel extends Equatable {
  /// "2.4GHz", "5GHz" or "6GHz".
  final String band;

  /// The channel the radio is on, or null when the router does not say.
  final int? channel;

  /// How much of that channel's airtime is in use, as a share (0–1,
  /// unrounded, as the service sets it), or null when it was not read.
  final double? utilizationShare;

  const ChannelCongestionRadioUIModel({
    required this.band,
    required this.channel,
    required this.utilizationShare,
  });

  /// [utilizationShare] as a whole percentage, or null when unknown.
  int? get utilizationPercent => sharePercent(utilizationShare);

  /// Whether the channel is at or above [busyChannelShare] (50 %).
  bool get isBusy => isBusyShare(utilizationShare);

  @override
  List<Object?> get props => [band, channel, utilizationShare];
}

/// Whether the channel each radio is on is busy (#1778): the Wi-Fi coverage
/// flow's second step. Read live, with no scan; a busy channel recommends
/// Channel Finder, which compares every channel.
class ChannelCongestionCheckUIModel extends DiagnosticStepUIModel {
  final List<ChannelCongestionRadioUIModel> radios;

  ChannelCongestionCheckUIModel({required this.radios})
      : super(
          step: DiagnosticStep.checkingChannelCongestion,
          severity: radios.any((r) => r.isBusy)
              ? DiagnosticSeverity.warning
              : radios.any((r) => r.utilizationShare != null)
                  ? DiagnosticSeverity.ok
                  : DiagnosticSeverity.skipped,
          titleKey: 'diagnostics_channel_congestion',
          descriptionKey: 'diagnostics_channel_congestion_desc',
          rawData: {
            for (final r in radios)
              r.band: {
                'channel': r.channel,
                'utilizationShare': r.utilizationShare,
              },
          },
        );

  /// One row per enabled radio of [wifiRadios].
  factory ChannelCongestionCheckUIModel.fromRadios(
          List<WifiRadioUIModel> wifiRadios) =>
      ChannelCongestionCheckUIModel(radios: [
        for (final radio in wifiRadios.where((r) => r.enable))
          ChannelCongestionRadioUIModel(
            band: radio.band,
            channel: radio.channelInUse,
            utilizationShare: radio.utilizationShare,
          ),
      ]);

  /// Whether any radio's channel is busy.
  bool get isCongested => radios.any((r) => r.isBusy);

  /// The busiest radio with a reading, or null when none was read.
  ChannelCongestionRadioUIModel? get busiest {
    ChannelCongestionRadioUIModel? busiest;
    for (final radio in radios) {
      final value = radio.utilizationShare;
      if (value == null) continue;
      if (busiest == null || value > busiest.utilizationShare!) {
        busiest = radio;
      }
    }
    return busiest;
  }
}

/// DNS lookup check result UI model.
class DnsLookupCheckUIModel extends DiagnosticStepUIModel {
  final String hostName;
  final List<String> resolvedIps;
  final String dnsServerUsed;
  final int responseTimeMs;
  final List<String> configuredDnsServers;

  DnsLookupCheckUIModel({
    required this.hostName,
    required this.resolvedIps,
    required this.dnsServerUsed,
    required this.responseTimeMs,
    required this.configuredDnsServers,
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: DiagnosticStep.dnsLookup,
          rawData: {
            'hostName': hostName,
            'resolvedIps': resolvedIps,
            'dnsServerUsed': dnsServerUsed,
            'responseTimeMs': responseTimeMs,
            'configuredDnsServers': configuredDnsServers,
          },
        );

  bool get hasResolved => resolvedIps.isNotEmpty;
}

/// Severity bucket for a single mesh node's backhaul health.
///
/// Graded on **RSSI and the last downlink rate**, never on a PHY rate:
/// `Device.{i}.BackhaulPHYRate` is not in the prplMesh schema and has no
/// replacement (#1555), so `_gradeMeshBackhaul` reads
/// `BackhaulStats.LastDataDownlinkRate` — an achieved throughput, not a
/// negotiated capability. A stale node is [weak] whatever its numbers say.
enum MeshBackhaulSeverity {
  /// Wired backhaul, or a wireless link with a strong RSSI and downlink rate.
  healthy,

  /// Wireless link with a marginal RSSI or downlink rate — or a stale node.
  weak,

  /// Wireless link with a poor RSSI or a very low downlink rate.
  poor,
}

/// Per-node backhaul health record.
class MeshNodeBackhaulUIModel extends Equatable {
  /// Stable node identifier (DataElements `Device.{i}.ID`, typically MAC).
  final String nodeId;

  /// Human-friendly label (manufacturer model, falls back to nodeId).
  final String label;

  /// Backhaul link type from codegen ("Wi-Fi" or "Ethernet"), or null when
  /// firmware named no medium for a link it did report.
  ///
  /// Nullable so the two tiles that render it can say `unknown` instead of
  /// naming a medium nothing measured — see `MeshBackhaulNodeRecord.linkType`,
  /// which this mirrors field for field.
  ///
  /// The only medium field. A `mediaType` string and a `phyRateMbps` used to sit
  /// beside it, both sourced from `Device.{i}.Backhaul*` paths absent from the
  /// prplMesh schema and both unread by every view (#1555).
  final String? linkType;

  /// Last data uplink rate observed in kbps (-1 if unknown).
  final int lastUplinkRateKbps;

  /// Last data downlink rate observed in kbps (-1 if unknown).
  final int lastDownlinkRateKbps;

  /// Backhaul RSSI in dBm (0 if unknown — wired backhaul).
  final int signalStrengthDbm;

  /// Whether this node is the controller (no backhaul of its own).
  final bool isController;

  /// Severity bucket for this node.
  final MeshBackhaulSeverity severity;

  /// Parent node ID (BackhaulDeviceID from codegen).
  final String? parentNodeId;

  /// Parent node label (resolved from nodeId → label map).
  final String? parentLabel;

  /// Last contact time (ISO 8601 from codegen).
  final String? lastContactTime;

  /// Whether this node is stale (> 5 minutes since last contact).
  final bool isStale;

  const MeshNodeBackhaulUIModel({
    required this.nodeId,
    required this.label,
    required this.linkType,
    required this.lastUplinkRateKbps,
    required this.lastDownlinkRateKbps,
    required this.signalStrengthDbm,
    required this.isController,
    required this.severity,
    this.parentNodeId,
    this.parentLabel,
    this.lastContactTime,
    this.isStale = false,
  });

  /// Whether this node's backhaul is wired.
  ///
  /// Routed through the shared predicate so this and the three other medium
  /// tests in the app cannot disagree about a spelling; null (unknown medium) is
  /// correctly not wired.
  bool get isWired => isMeshBackhaulEthernet(linkType);

  @override
  List<Object?> get props => [
        nodeId,
        label,
        linkType,
        lastUplinkRateKbps,
        lastDownlinkRateKbps,
        signalStrengthDbm,
        isController,
        severity,
        parentNodeId,
        parentLabel,
        lastContactTime,
        isStale,
      ];
}

/// Mesh backhaul check result UI model (Flow: meshBackhaul).
///
/// `nodes` excludes the controller. When `nodes` is empty the deployment is a
/// single-router setup and the step is reported as [DiagnosticSeverity.skipped].
class MeshBackhaulCheckUIModel extends DiagnosticStepUIModel {
  final List<MeshNodeBackhaulUIModel> nodes;

  MeshBackhaulCheckUIModel({
    required this.nodes,
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: DiagnosticStep.checkingMeshBackhaul,
          rawData: {
            'nodeCount': nodes.length,
            'poorCount': nodes
                .where((n) => n.severity == MeshBackhaulSeverity.poor)
                .length,
            'weakCount': nodes
                .where((n) => n.severity == MeshBackhaulSeverity.weak)
                .length,
          },
        );

  int get poorCount =>
      nodes.where((n) => n.severity == MeshBackhaulSeverity.poor).length;
  int get weakCount =>
      nodes.where((n) => n.severity == MeshBackhaulSeverity.weak).length;
  bool get hasIssues => poorCount > 0 || weakCount > 0;
}

/// Intermittent connection check result UI model (Flow 4).
class IntermittentCheckUIModel extends DiagnosticStepUIModel {
  final int uptimeSeconds;
  final String uptimeFormatted;
  final double pingSuccessRate;
  final int averageLatencyMs;
  final int jitterMs;
  final bool hasHighJitter;
  final bool hasPacketLoss;
  final bool recentReboot;

  IntermittentCheckUIModel({
    required this.uptimeSeconds,
    required this.uptimeFormatted,
    required this.pingSuccessRate,
    required this.averageLatencyMs,
    required this.jitterMs,
    required this.hasHighJitter,
    required this.hasPacketLoss,
    required this.recentReboot,
    required super.severity,
    required super.titleKey,
    required super.descriptionKey,
  }) : super(
          step: DiagnosticStep.pingInternet,
          rawData: {
            'uptimeSeconds': uptimeSeconds,
            'pingSuccessRate': pingSuccessRate,
            'averageLatencyMs': averageLatencyMs,
            'jitterMs': jitterMs,
          },
        );

  bool get hasIssues => hasHighJitter || hasPacketLoss || recentReboot;
}
