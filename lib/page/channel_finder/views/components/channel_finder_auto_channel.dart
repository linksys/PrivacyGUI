import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/channel_finder/models/auto_channel_status.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// What the router's automatic channel selection last did, one line per band
/// (#2010): "5GHz · Checked 3 days ago, channel kept".
///
/// Shared by the page, in a card of its own, and the dashboard card, in a
/// block, so the two say the same thing. It only shows: the router re-checks
/// the channel by itself, and the app has no action for it.
class ChannelFinderAutoChannel extends StatelessWidget {
  const ChannelFinderAutoChannel({super.key, required this.statuses});

  final List<AutoChannelStatus> statuses;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppText.labelLarge(loc(context).channelFinderAutoChannel),
        for (final status in statuses) ...[
          AppGap.xs(),
          AppText.bodySmall(
            '${status.band} · ${autoChannelStatusText(context, status)}',
            color: colors.onSurfaceVariant,
          ),
        ],
      ],
    );
  }
}

/// The line for one band, without the band.
///
/// The age is counted from now, by this device's clock, in hours under a day
/// and in days after: the check runs at 02:00 router time, which a remote
/// session may see in another time zone, so the line never names a time of
/// day or a "last night".
String autoChannelStatusText(BuildContext context, AutoChannelStatus status) {
  final l10n = loc(context);
  final channel = status.channel?.toString() ?? '--';
  final checkedAt = status.checkedAt;
  final age = checkedAt == null ? '' : _age(context, checkedAt);
  return switch (status.kind) {
    AutoChannelStatusKind.kept => l10n.channelFinderAutoChannelKept(age),
    AutoChannelStatusKind.changed => status.channel == null
        ? l10n.channelFinderAutoChannelChangedElsewhere(age)
        : l10n.channelFinderAutoChannelChanged(age, channel),
    AutoChannelStatusKind.failed => l10n.channelFinderAutoChannelFailed(age),
    AutoChannelStatusKind.notChecked => l10n.channelFinderAutoChannelNotChecked,
    AutoChannelStatusKind.movedByRadar =>
      l10n.channelFinderAutoChannelRadar(channel),
    AutoChannelStatusKind.off => l10n.channelFinderAutoChannelOff,
  };
}

/// How long ago [time] was: "just now" under an hour (or for a time this
/// device's clock puts in the future), then whole hours, then whole days.
String _age(BuildContext context, DateTime time) {
  final age = clock.now().difference(time);
  if (age.inHours < 1) return loc(context).channelFinderJustNow;
  if (age.inDays < 1) return loc(context).channelFinderHoursAgo(age.inHours);
  return loc(context).channelFinderDaysAgo(age.inDays);
}
