import 'package:equatable/equatable.dart';
import 'package:privacy_gui/page/_shared/models/wifi_band.dart';
import 'package:privacy_gui/page/_shared/models/wifi_radio_ui_model.dart';

/// Which line Channel Finder shows for one band's automatic channel
/// selection (#2010).
enum AutoChannelStatusKind {
  /// Auto channel is on and the last scheduled check kept the channel.
  kept,

  /// Auto channel is on and the last scheduled check moved the radio.
  changed,

  /// Auto channel is on and the last scheduled check did not finish.
  failed,

  /// Auto channel is on and the router has not checked the channel yet.
  notChecked,

  /// A radar detection moved the radio, after the last scheduled check or
  /// with Auto channel off.
  movedByRadar,

  /// Auto channel is off.
  off,
}

/// What the router's automatic channel selection last did on one band, for
/// the Channel Finder page and card (#2010, linksys/FWDEV#324).
///
/// The router re-checks the channel of every radio with Auto channel on
/// every 5 days at 02:00 router time, and records when it did and what came
/// of it. There is no manual action: this only says what happened.
class AutoChannelStatus extends Equatable {
  /// "2.4GHz", "5GHz" or "6GHz".
  final String band;

  final AutoChannelStatusKind kind;

  /// When the last scheduled check ran; set for [AutoChannelStatusKind.kept],
  /// [AutoChannelStatusKind.changed] and [AutoChannelStatusKind.failed].
  final DateTime? checkedAt;

  /// The channel the line names: for [AutoChannelStatusKind.movedByRadar] the
  /// channel the radio is on; for [AutoChannelStatusKind.changed] the channel
  /// the check moved it to, which is the one in use only while the check's
  /// move is the last one. Null for every other kind, and when there is none
  /// to name.
  final int? channel;

  /// The band, for ordering and for matching a scan's band: the radio's
  /// (#2189). [band] is what to show. Not part of equality: it follows [band].
  final WifiBand wifiBand;

  const AutoChannelStatus({
    required this.band,
    this.wifiBand = WifiBand.unknown,
    required this.kind,
    this.checkedAt,
    this.channel,
  });

  /// One status per enabled radio of [radios], 2.4 GHz first. A radio with
  /// nothing to say is left out (see [of]).
  static List<AutoChannelStatus> ofRadios(List<WifiRadioUIModel> radios) {
    return [
      for (final radio in radios)
        if (of(radio) case final status?) status,
    ]..sort((a, b) => a.wifiBand.index.compareTo(b.wifiBand.index));
  }

  /// The line for [radio], or null when there is none to show: the radio is
  /// off, or Auto channel is on and the router does not report its checks.
  ///
  /// - A radar move (`Auto_DFS`) wins when it is newer than the last check,
  ///   or when Auto channel is off: the router moves even a fixed channel
  ///   away from radar, and that is why such a radio is not where it was set.
  /// - With Auto channel off, a radio keeps the record of its last check from
  ///   before, so the record is not read.
  /// - With Auto channel on, the line is the last check's outcome.
  static AutoChannelStatus? of(WifiRadioUIModel radio) {
    if (!radio.enable) return null;
    final checkedAt = radio.autoChannelCheckTime;

    if (radio.channelSelectionReason == ChannelSelectionReason.autoDfs) {
      // Two clocks: `changedAt` is this device's (the read's time minus
      // `ChannelLastChange`), `checkedAt` the router's. They disagree by the
      // two clocks' skew, so a radar move within that skew of a check can be
      // ordered either way; elsewhere the check and a move are hours apart.
      final changedAt = radio.channelLastChangedAt;
      final newerThanCheck = checkedAt == null ||
          (changedAt != null && changedAt.isAfter(checkedAt));
      if (!radio.autoChannelEnable || newerThanCheck) {
        return AutoChannelStatus(
          band: radio.band,
          wifiBand: radio.wifiBand,
          kind: AutoChannelStatusKind.movedByRadar,
          channel: radio.channelInUse,
        );
      }
    }

    if (!radio.autoChannelEnable) {
      return AutoChannelStatus(
          band: radio.band,
          wifiBand: radio.wifiBand,
          kind: AutoChannelStatusKind.off);
    }

    AutoChannelStatus checked(AutoChannelStatusKind kind) => AutoChannelStatus(
          band: radio.band,
          wifiBand: radio.wifiBand,
          kind: kind,
          checkedAt: checkedAt,
          // The channel in use is the check's only while the check made the
          // last move (`Auto_Refresh`). The record survives a later move: a
          // save or Auto turned back on restarts the radio, which re-runs the
          // automatic selection (`Auto_Startup`) and keeps the `Changed`.
          // Only a changed line names a channel.
          channel: kind == AutoChannelStatusKind.changed &&
                  radio.channelSelectionReason ==
                      ChannelSelectionReason.autoRefresh
              ? radio.channelInUse
              : null,
        );

    return switch (radio.autoChannelCheckResult) {
      null => null,
      AutoChannelCheckResult.none => AutoChannelStatus(
          band: radio.band,
          wifiBand: radio.wifiBand,
          kind: AutoChannelStatusKind.notChecked),
      // An outcome with no time contradicts itself; it is left out rather
      // than shown with a made-up age.
      _ when checkedAt == null => null,
      AutoChannelCheckResult.kept => checked(AutoChannelStatusKind.kept),
      AutoChannelCheckResult.changed => checked(AutoChannelStatusKind.changed),
      AutoChannelCheckResult.failed => checked(AutoChannelStatusKind.failed),
    };
  }

  @override
  List<Object?> get props => [band, kind, checkedAt, channel];
}
