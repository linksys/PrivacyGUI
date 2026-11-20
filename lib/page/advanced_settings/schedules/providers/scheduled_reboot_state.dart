import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/jnap/models/scheduled_reboot_settings.dart';

class ScheduledRebootState extends Equatable {
  const ScheduledRebootState({required this.settings});

  final ScheduledRebootSettings settings;

  /// The service provider has locked the schedule: show it read-only.
  bool get isReadOnly => settings.isLockedByServiceProvider;

  ScheduledRebootState copyWith({ScheduledRebootSettings? settings}) =>
      ScheduledRebootState(settings: settings ?? this.settings);

  @override
  List<Object?> get props => [settings];
}
