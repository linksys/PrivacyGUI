import 'package:equatable/equatable.dart';
import 'package:privacy_gui/framework/empty_status.dart';
import 'package:privacy_gui/framework/feature_state.dart';
import 'package:privacy_gui/framework/preservable.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';

/// What the PnP Night Mode step edits: one switch (#1901).
///
/// [on] is night mode as the step shows it: on whenever the router keeps any
/// hour dark (Night mode, Always off, or a schedule written elsewhere), off when
/// the lights behave normally all day. [routerHolds] is what the router held
/// when the wizard read it, for the step's summary line; the step never edits
/// it, so it is the same in the draft's original and current.
class PnpNightModeSettings extends Equatable {
  const PnpNightModeSettings({required this.on, this.routerHolds});

  final bool on;
  final NightModeSetting? routerHolds;

  PnpNightModeSettings copyWith({bool? on}) =>
      PnpNightModeSettings(on: on ?? this.on, routerHolds: routerHolds);

  @override
  List<Object?> get props => [on, routerHolds];
}

/// The PnP Night Mode step's draft: the switch as read and as edited.
class PnpNightModeDraftState
    extends FeatureState<PnpNightModeSettings, EmptyStatus> {
  const PnpNightModeDraftState(
      {required super.settings, super.status = const EmptyStatus()});

  /// A draft that begins at [read] — what the wizard read from the router.
  factory PnpNightModeDraftState.from(PnpNightModeSettings read) =>
      PnpNightModeDraftState(
          settings: Preservable(original: read, current: read));

  @override
  PnpNightModeDraftState copyWith({
    Preservable<PnpNightModeSettings>? settings,
    EmptyStatus? status,
  }) =>
      PnpNightModeDraftState(
        settings: settings ?? this.settings,
        status: status ?? this.status,
      );

  @override
  Map<String, dynamic> toMap() => {
        'originalOn': settings.original.on,
        'currentOn': settings.current.on,
      };
}
