import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/jnap/actions/better_action.dart';
import 'package:privacy_gui/core/jnap/command/base_command.dart';
import 'package:privacy_gui/core/jnap/models/scheduled_reboot_settings.dart';
import 'package:privacy_gui/core/jnap/router_repository.dart';
import 'package:privacy_gui/page/advanced_settings/schedules/providers/scheduled_reboot_state.dart';

final scheduledRebootProvider =
    NotifierProvider<ScheduledRebootNotifier, ScheduledRebootState>(
        () => ScheduledRebootNotifier());

/// Scheduled reboot of the whole network (PRODUCT_MANAGEMENT#155).
/// The router owns the rules; this notifier only reads and writes them.
class ScheduledRebootNotifier extends Notifier<ScheduledRebootState> {
  /// Picks the first-time default reboot minute (REQ-2: a random time between
  /// 02:00 and 05:00, so subscribers' schedules don't all land together).
  @visibleForTesting
  static int Function() defaultMinute = () => 120 + Random().nextInt(180);

  @override
  ScheduledRebootState build() => const ScheduledRebootState(
        settings: ScheduledRebootSettings(
          schedule: ScheduledRebootSchedule(isEnabled: false),
        ),
      );

  Future<ScheduledRebootState> fetch([bool force = false]) {
    return ref
        .read(routerRepositoryProvider)
        .send(JNAPAction.getScheduledRebootSettings,
            auth: true, fetchRemote: force)
        .then((value) {
      state = state.copyWith(
          settings: ScheduledRebootSettings.fromMap(value.output));
      return state;
    });
  }

  Future<ScheduledRebootState> save() {
    return ref
        .read(routerRepositoryProvider)
        .send(
          JNAPAction.setScheduledRebootSettings,
          auth: true,
          fetchRemote: true,
          cacheLevel: CacheLevel.noCache,
          data: state.settings.schedule.toMap(),
        )
        .then((_) => fetch(true));
  }

  /// "Use my provider's schedule" (REQ-11).
  Future<ScheduledRebootState> revertToServiceProviderSchedule() {
    return ref
        .read(routerRepositoryProvider)
        .send(
          JNAPAction.revertToServiceProviderSchedule,
          auth: true,
          fetchRemote: true,
          cacheLevel: CacheLevel.noCache,
        )
        .then((_) => fetch(true));
  }

  void setSchedule(ScheduledRebootSchedule schedule) {
    state = state.copyWith(settings: state.settings.copyWith(schedule: schedule));
  }

  /// Turn the schedule on or off. Turning it on when the router has no
  /// schedule (never set, or turned off) starts from the REQ-2 defaults:
  /// weekly on Sunday, at a random minute 02:00-05:00. The subscriber can
  /// change any of it before saving.
  void setEnabled(bool enabled) {
    var schedule = state.settings.schedule.copyWith(isEnabled: enabled);
    if (enabled && !state.settings.hasRouterTime) {
      schedule = schedule.copyWith(
        frequency: ScheduledRebootFrequency.weekly,
        dayOfWeek: RebootDayOfWeek.sunday,
        timeMinutes: defaultMinute(),
      );
    }
    setSchedule(schedule);
  }
}
