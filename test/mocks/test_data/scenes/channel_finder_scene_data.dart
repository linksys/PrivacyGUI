/// Composed scenes for the Channel Finder dashboard card (#1778): one per state
/// the card renders, ready to hand to `channelFinderOverrides`.
///
/// [channelFinderDoneState] is the card's default fixture — the one
/// `kitchenSinkOverrides()` feeds every dashboard harness. The other three are
/// the layout gate's data profiles for this card (`card_data_profiles.dart`):
/// each renders a different tree, so a clean verdict on one says nothing about
/// the others.
library;

import 'package:clock/clock.dart';
import 'package:privacy_gui/core/usp/models/data_elements_encodings.dart';
import 'package:privacy_gui/page/_shared/services/wifi_band_reader.dart';
import 'package:privacy_gui/page/_shared/models/wifi_band.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/channel_finder/models/auto_channel_status.dart';
import 'package:privacy_gui/page/channel_finder/models/channel_finder_ui_model.dart';
import 'package:privacy_gui/page/channel_finder/providers/channel_finder_state.dart';

/// A three-band result, at the card's widest: a 3-digit 6 GHz channel, one
/// band whose in-use channel was not measured (so it reads the longest
/// busyness string), and network counts of none, one and several.
///
/// The time is only ever shown as a time of day, and nothing compares it with
/// the clock, so a fixed one cannot go stale.
final channelFinderTriBandResult = ChannelFinderResultUIModel(
  scannedAt: DateTime(2026, 11, 26, 10, 54),
  bands: const [
    ChannelBandScanUIModel(
        band: '2.4GHz',
        wifiBand: WifiBand.ghz2_4,
        channelInUse: 11,
        channels: [
          ChannelScanUIModel(
              channel: 1,
              utilizationShare: 60 / 255,
              isInUse: false,
              neighbors: []),
          ChannelScanUIModel(
            channel: 11,
            // 72 %: over the 50 % line, so the bar takes the warning colour.
            utilizationShare: 184 / 255,
            isInUse: true,
            neighbors: [
              ChannelNeighborUIModel(
                  ssid: 'Cafe', bssid: 'aa:bb:cc:00:0b:01', signalDbm: -52),
              ChannelNeighborUIModel(
                  ssid: '', bssid: 'aa:bb:cc:00:0b:02', signalDbm: -71),
              ChannelNeighborUIModel(
                  ssid: 'Office', bssid: 'aa:bb:cc:00:0b:03', signalDbm: -80),
            ],
          ),
        ]),
    ChannelBandScanUIModel(
        band: '5GHz',
        wifiBand: WifiBand.ghz5,
        channelInUse: 149,
        channels: [
          ChannelScanUIModel(
            channel: 149,
            // The channel scan did not reach it: "Busyness not measured".
            utilizationShare: null,
            isInUse: true,
            neighbors: [
              ChannelNeighborUIModel(
                  ssid: 'Lobby', bssid: 'aa:bb:cc:00:95:01', signalDbm: -45),
            ],
          ),
        ]),
    ChannelBandScanUIModel(
        band: '6GHz',
        wifiBand: WifiBand.ghz6,
        channelInUse: 229,
        channels: [
          ChannelScanUIModel(
              channel: 229,
              utilizationShare: 10 / 255,
              isInUse: true,
              neighbors: []),
        ]),
  ],
);

/// No scan this session: the card says so and offers the button.
const channelFinderIdleState = ChannelFinderState();

/// The last scan finished: one row per band. The default fixture.
final channelFinderDoneState = ChannelFinderState(
  phase: ChannelFinderPhase.done,
  lastResult: channelFinderTriBandResult,
);

/// A second scan measuring channels, the longer of the two stage strings, with
/// the first scan's rows still shown under the loader.
final channelFinderScanningState = ChannelFinderState(
  phase: ChannelFinderPhase.scanning,
  stage: ChannelFinderScanStage.channels,
  lastResult: channelFinderTriBandResult,
);

/// A second scan that failed: the error above the first scan's rows — the
/// card's tallest state.
final channelFinderFailedState = ChannelFinderState(
  phase: ChannelFinderPhase.failed,
  lastResult: channelFinderTriBandResult,
  error: const TimeoutError(detail: 'ChannelScanRequest() did not complete'),
);

/// The automatic channel lines the card and the page show by default (#2010):
/// Auto off on 2.4 GHz, a check that moved 5 GHz to a 3-digit channel 23
/// hours ago, and a 6 GHz check that did not finish 12 days ago. With
/// [channelFinderAutoChannelOtherStatuses] and
/// [channelFinderAutoChannelNotCheckedStatuses], every line is rendered; the
/// first two lists split the longest lines (both `changed` forms, `failed`,
/// `movedByRadar`) between them.
///
/// A getter, not a `final`: the line counts its age from now, so the times are
/// taken again on every read. A top-level `final` is taken once per test file,
/// and a sweep runs for minutes, so "23 hours ago" read as "1 day ago" by the
/// time the later cells rendered (measured on the page sweep's 1280px cell). The
/// trailing `59` minutes and seconds keep the age at the widest number of its
/// unit through the milliseconds before layout (see `testDhcpClients`).
List<AutoChannelStatus> get channelFinderAutoChannelStatuses => [
      const AutoChannelStatus(
          band: '2.4GHz',
          wifiBand: WifiBand.ghz2_4,
          kind: AutoChannelStatusKind.off),
      AutoChannelStatus(
        band: '5GHz',
        wifiBand: WifiBand.ghz5,
        kind: AutoChannelStatusKind.changed,
        checkedAt: clock
            .now()
            .subtract(const Duration(hours: 23, minutes: 59, seconds: 59)),
        channel: 149,
      ),
      AutoChannelStatus(
        band: '6GHz',
        wifiBand: WifiBand.ghz6,
        kind: AutoChannelStatusKind.failed,
        checkedAt: clock.now().subtract(
            const Duration(days: 12, hours: 23, minutes: 59, seconds: 59)),
      ),
    ];

/// The other automatic channel lines: a check that kept the channel, a radar
/// move to a 3-digit channel, and a check that moved 6 GHz 12 days ago, which
/// has moved again since, so the line names no channel ("moved to another
/// channel", PR #2116 review). A getter for the reason
/// [channelFinderAutoChannelStatuses] is.
List<AutoChannelStatus> get channelFinderAutoChannelOtherStatuses => [
      AutoChannelStatus(
        band: '2.4GHz',
        wifiBand: WifiBand.ghz2_4,
        kind: AutoChannelStatusKind.kept,
        checkedAt: clock
            .now()
            .subtract(const Duration(hours: 23, minutes: 59, seconds: 59)),
      ),
      const AutoChannelStatus(
          band: '5GHz',
          wifiBand: WifiBand.ghz5,
          kind: AutoChannelStatusKind.movedByRadar,
          channel: 100),
      AutoChannelStatus(
        band: '6GHz',
        wifiBand: WifiBand.ghz6,
        kind: AutoChannelStatusKind.changed,
        checkedAt: clock.now().subtract(
            const Duration(days: 12, hours: 23, minutes: 59, seconds: 59)),
      ),
    ];

/// Both bands of the bench as a freshly flashed image reads them: Auto on, no
/// check yet (2026-12-15, M60 `2.0.5.26121310`).
const channelFinderAutoChannelNotCheckedStatuses = [
  AutoChannelStatus(
      band: '2.4GHz',
      wifiBand: WifiBand.ghz2_4,
      kind: AutoChannelStatusKind.notChecked),
  AutoChannelStatus(
      band: '5GHz',
      wifiBand: WifiBand.ghz5,
      kind: AutoChannelStatusKind.notChecked),
];

/// A page-sized result, shaped after the M60 bench scan of 2026-11-26 (#1778):
/// every 2.4 GHz channel 1–11 and the eight US 5 GHz channels, with the
/// utilizations measured there, plus a 6 GHz band with 3-digit channels. One
/// 5 GHz channel was not measured, so its row reads the longest busyness
/// string. The neighbours are made up; their counts are the bench's.
final channelFinderPageResult = ChannelFinderResultUIModel(
  scannedAt: DateTime(2026, 11, 26, 14, 13),
  bands: [
    _band('2.4GHz', inUse: 1, rows: const [
      (1, 59, 4),
      (2, 42, 2),
      (3, 37, 0),
      (4, 107, 4),
      (5, 76, 0),
      (6, 97, 0),
      (7, 99, 6),
      (8, 141, 3),
      (9, 49, 0),
      (10, 70, 0),
      (11, 78, 2),
    ]),
    _band('5GHz', inUse: 48, rows: const [
      (36, 8, 3),
      (40, 3, 1),
      (44, 2, 0),
      (48, 13, 4),
      (149, 7, 2),
      (153, 10, 0),
      (157, 5, 2),
      (161, null, 0),
    ]),
    _band('6GHz', inUse: 229, rows: const [
      (197, 6, 0),
      (213, 18, 1),
      (229, 10, 0),
    ]),
  ],
);

/// A finished scan of [channelFinderPageResult]: the page's sweep fixture.
final channelFinderPageDoneState = ChannelFinderState(
  phase: ChannelFinderPhase.done,
  lastResult: channelFinderPageResult,
);

/// One band of [channelFinderPageResult] from (channel, utilization, networks)
/// rows; network i of a channel is -40 - 7i dBm, and every third one hides its
/// name.
ChannelBandScanUIModel _band(
  String band, {
  required int inUse,
  required List<(int, int?, int)> rows,
}) =>
    ChannelBandScanUIModel(
      band: band,
      wifiBand: wifiBandOf(band),
      channelInUse: inUse,
      channels: [
        for (final (channel, utilization, networks) in rows)
          ChannelScanUIModel(
            channel: channel,
            utilizationShare: utilizationShareOf(utilization),
            isInUse: channel == inUse,
            neighbors: [
              for (var i = 0; i < networks; i++)
                ChannelNeighborUIModel(
                  ssid: i % 3 == 2 ? '' : 'Neighbour $channel-${i + 1}',
                  bssid:
                      'aa:bb:cc:${channel.toRadixString(16).padLeft(2, '0')}:00:0${i + 1}',
                  signalDbm: -40 - 7 * i,
                ),
            ],
          ),
      ],
    );
