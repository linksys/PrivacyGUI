// Shared WiFi channel helpers: TR-181 PossibleChannels parsing,
// OperatingFrequencyBand normalization and DFS (IEEE 802.11h) channel
// classification/filtering. Pure functions with no Flutter or provider
// dependencies — safe to import from services and widgets.

/// Parses a TR-181 `PossibleChannels` string into a sorted list of channel
/// numbers. Handles comma-separated values and range notation.
/// e.g. "1-13,36,40,44,48" → [1,2,3,4,5,6,7,8,9,10,11,12,13,36,40,44,48]
List<int> parsePossibleChannels(String raw) {
  if (raw.isEmpty) return const [];
  final result = <int>[];
  for (final part in raw.split(',')) {
    final trimmed = part.trim();
    if (trimmed.contains('-')) {
      final bounds = trimmed.split('-');
      // Skip malformed range tokens (e.g. "1-2-3").
      if (bounds.length != 2) continue;
      final start = int.tryParse(bounds[0].trim());
      final end = int.tryParse(bounds[1].trim());
      if (start != null && end != null) {
        // Inverted ranges (start > end) naturally yield nothing.
        for (var i = start; i <= end; i++) {
          result.add(i);
        }
      }
    } else {
      final ch = int.tryParse(trimmed);
      if (ch != null) result.add(ch);
    }
  }
  // Drop non-positive channels: TR-181 PossibleChannels "0" is an auto/any
  // sentinel, not a real channel, and channel 0 must never reach the dropdown
  // or be sent to firmware.
  result.removeWhere((ch) => ch <= 0);
  result.sort();
  return result;
}

/// Parses a TR-181 `ChannelsInUse` string into the channel the radio is on, or
/// null when that is unknown (#1782).
///
/// FL-WRT 2.0 reads it from the driver and sends one number, the primary
/// channel, even at 80 MHz and wider. A failed read comes back as "", and
/// TR-181 also allows a list or a range of the channels the radio sees in use,
/// which name no one channel; both are unknown, as is "0", which is no channel.
/// Never fall back to `Channel`: that is the configured value, which a fixed
/// channel keeps when hostapd's 20/40 MHz coexistence check moves the radio.
int? parseChannelInUse(String raw) {
  final channel = int.tryParse(raw.trim());
  return channel != null && channel > 0 ? channel : null;
}

/// 5 GHz DFS channels (IEEE 802.11h): UNII-2A (52–64) + UNII-2C (100–144).
/// These are the only channels subject to Dynamic Frequency Selection; 2.4 GHz
/// and 6 GHz channels are never DFS.
///
/// Regulatory scope: this is the US/FCC (UNII-2A/2C) set. Other domains differ
/// (e.g. ETSI weather-radar restrictions, MIC/Japan assignments) — extend or
/// parameterize per regulatory domain if multi-market support is required.
const Set<int> dfsChannels5GHz = {
  52, 56, 60, 64, //
  100, 104, 108, 112, 116, 120, 124, 128, 132, 136, 140, 144,
};

/// A TR-181 `OperatingFrequencyBand` as the normalized band string
/// ("2.4GHz" / "5GHz" / "6GHz"); a value it does not recognise comes back
/// as it is.
String normalizeWifiBand(String rawBand) {
  final lower = rawBand.toLowerCase();
  if (lower.contains('6g') || lower.contains('6 g')) return '6GHz';
  if (lower.contains('5g') || lower.contains('5 g')) return '5GHz';
  if (lower.contains('2.4') || lower.contains('2_4')) return '2.4GHz';
  return rawBand;
}

/// True only for 5 GHz DFS channels. [band] is the normalized band string
/// ("2.4GHz" / "5GHz" / "6GHz").
bool isDfsChannel(int channel, {required String band}) =>
    band == '5GHz' && dfsChannels5GHz.contains(channel);

/// Removes DFS channels when DFS is disabled. Returns [channels] unchanged when
/// DFS is enabled or when the band is not 5 GHz (DFS applies only to 5 GHz).
///
/// The firmware does not trim `PossibleChannels` by DFS state, and TR-181
/// exposes no DFS-vs-non-DFS channel field, so the client filters here.
List<int> filterDfsChannels(
  List<int> channels, {
  required String band,
  required bool dfsEnabled,
}) =>
    (dfsEnabled || band != '5GHz')
        ? channels
        : channels.where((ch) => !dfsChannels5GHz.contains(ch)).toList();

/// A DataElements `Utilization` (0–255, where 255 is all of the airtime) as
/// the share of the channel's airtime in use, 0–1, or null when it is
/// unknown. The one conversion from the router's scale, for the services that
/// read it: the Wi-Fi data service (each radio's channel) and Channel Finder's
/// (each scanned channel). Nothing above them sees the 0–255 scale (#2190).
///
/// Unrounded, so a bar is drawn at the share the router reported and two
/// readings that round to the same percentage still compare as they did.
double? utilizationShareOf(int? utilization) =>
    utilization == null ? null : utilization / 255;

/// Share of a channel's airtime from which it counts as busy: 50 %. Channel
/// Finder draws a channel at or above it in the theme's warning colour, and
/// the diagnostics congestion step warns when the channel a radio is on
/// reaches it (#1778). On the router's scale that is 128 and up: 127 is
/// 49.8 %, 128 is 50.2 %.
const busyChannelShare = 0.5;

/// A share of airtime ([utilizationShareOf]) as a whole percentage, or null
/// when it is unknown: what the Channels tab, Channel Finder and the
/// diagnostics congestion step print (#1778).
int? sharePercent(double? share) =>
    share == null ? null : (share * 100).round();

/// Whether a share of airtime is at or above [busyChannelShare]. Unknown is
/// not busy.
bool isBusyShare(double? share) => share != null && share >= busyChannelShare;
