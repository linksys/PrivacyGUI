import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/core/jnap/models/scheduled_reboot_settings.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/advanced_settings/schedules/providers/scheduled_reboot_provider.dart';
import 'package:privacy_gui/page/advanced_settings/schedules/providers/scheduled_reboot_state.dart';
import 'package:privacy_gui/page/advanced_settings/schedules/views/scheduled_reboot_texts.dart';
import 'package:privacy_gui/page/components/mixin/page_snackbar_mixin.dart';
import 'package:privacy_gui/page/components/mixin/preserved_state_mixin.dart';
import 'package:privacy_gui/page/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/page/components/styled/styled_page_view.dart';
import 'package:privacy_gui/page/components/views/arguments_view.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/card/card.dart';
import 'package:privacygui_widgets/widgets/card/info_card.dart';
import 'package:privacygui_widgets/widgets/card/setting_card.dart';
import 'package:privacygui_widgets/widgets/dropdown/dropdown_button.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';

/// Scheduled reboot of the whole network (PRODUCT_MANAGEMENT#155, REQ-3).
class ScheduledRebootView extends ArgumentsConsumerStatefulView {
  const ScheduledRebootView({super.key, super.args});

  @override
  ConsumerState<ScheduledRebootView> createState() =>
      _ScheduledRebootViewState();
}

class _ScheduledRebootViewState extends ConsumerState<ScheduledRebootView>
    with
        PreservedStateMixin<ScheduledRebootState, ScheduledRebootView>,
        PageSnackbarMixin {
  @override
  void initState() {
    super.initState();
    doSomethingWithSpinner(
        context,
        ref.read(scheduledRebootProvider.notifier).fetch(true).then((value) {
          preservedState = value;
          return value;
        }));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(scheduledRebootProvider);
    final notifier = ref.read(scheduledRebootProvider.notifier);
    final schedule = state.settings.schedule;
    final readOnly = state.isReadOnly;
    return StyledAppPageView(
      title: loc(context).scheduledReboot,
      onBackTap: isStateChanged(state)
          ? () {
              showUnsavedAlert(context).then((value) {
                if (value == true) {
                  notifier.fetch();
                  context.pop();
                }
              });
            }
          : null,
      bottomBar: PageBottomBar(
        isPositiveEnabled: !readOnly && isStateChanged(state) && schedule.isValid,
        onPositiveTap: () {
          doSomethingWithSpinner(
              context,
              notifier.save().then((value) {
                preservedState = value;
                showSuccessSnackBar(loc(context).saved);
              }).onError((error, stackTrace) {
                showErrorMessageSnackBar(error);
              }));
        },
      ),
      child: (context, constraints) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (readOnly) ...[
              AppCard(
                child: AppText.labelLarge(loc(context).scheduledRebootManaged),
              ),
              const AppGap.medium(),
            ],
            AppInfoCard(
              title: loc(context).scheduledReboot,
              description: loc(context).scheduledRebootDescription,
              trailing: Padding(
                padding: const EdgeInsets.only(left: Spacing.medium),
                child: AppSwitch(
                  identifier: 'scheduled-reboot-toggle',
                  semanticLabel: loc(context).scheduledReboot,
                  value: schedule.isEnabled,
                  onChanged: readOnly ? null : notifier.setEnabled,
                ),
              ),
            ),
            if (schedule.isEnabled) ...[
              const AppGap.medium(),
              _scheduleCard(schedule, readOnly),
            ],
            const AppGap.medium(),
            _statusCard(state),
            const AppGap.medium(),
            AppText.bodyMedium(loc(context).scheduledRebootPoweredOffNote),
            if (state.settings.canUseServiceProviderSchedule && !readOnly) ...[
              const AppGap.medium(),
              AppTextButton(
                loc(context).scheduledRebootUseProviderSchedule,
                identifier: 'scheduled-reboot-use-provider',
                onTap: () {
                  doSomethingWithSpinner(
                      context,
                      notifier.revertToServiceProviderSchedule().then((value) {
                        preservedState = value;
                        showSuccessSnackBar(loc(context).saved);
                      }).onError((error, stackTrace) {
                        showErrorMessageSnackBar(error);
                      }));
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _scheduleCard(ScheduledRebootSchedule schedule, bool readOnly) {
    final notifier = ref.read(scheduledRebootProvider.notifier);
    final texts = ScheduledRebootTexts(context);
    void update(ScheduledRebootSchedule s) => notifier.setSchedule(s);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppDropdownButton<ScheduledRebootFrequency>(
            identifier: 'scheduled-reboot-frequency',
            title: loc(context).scheduledRebootFrequency,
            items: ScheduledRebootFrequency.values,
            selected: schedule.frequency,
            label: texts.frequencyName,
            onChanged:
                readOnly ? null : (v) => update(schedule.copyWith(frequency: v)),
          ),
          const AppGap.medium(),
          if (schedule.frequency == ScheduledRebootFrequency.selectedDays) ...[
            AppText.labelLarge(loc(context).scheduledRebootDays),
            Wrap(
              spacing: Spacing.medium,
              children: [
                for (final day in RebootDayOfWeek.values)
                  AppCheckbox(
                    identifier: 'scheduled-reboot-day-${day.name}',
                    text: texts.dayName(day),
                    value: schedule.daysOfWeek.contains(day),
                    onChanged: readOnly
                        ? null
                        : (checked) {
                            final days = [...schedule.daysOfWeek]..remove(day);
                            if (checked == true) days.add(day);
                            update(schedule.copyWith(daysOfWeek: days));
                          },
                  ),
              ],
            ),
            if (schedule.daysOfWeek.isEmpty)
              AppText.bodySmall(loc(context).scheduledRebootSelectADay,
                  color: Theme.of(context).colorScheme.error),
            const AppGap.medium(),
          ],
          if (schedule.frequency == ScheduledRebootFrequency.weekly) ...[
            AppDropdownButton<RebootDayOfWeek>(
              identifier: 'scheduled-reboot-weekday',
              title: loc(context).scheduledRebootDay,
              items: RebootDayOfWeek.values,
              selected: schedule.dayOfWeek,
              label: texts.dayName,
              onChanged:
                  readOnly ? null : (v) => update(schedule.copyWith(dayOfWeek: v)),
            ),
            const AppGap.medium(),
          ],
          if (schedule.frequency == ScheduledRebootFrequency.monthly) ...[
            AppDropdownButton<int>(
              identifier: 'scheduled-reboot-month-day',
              title: loc(context).scheduledRebootDayOfMonth,
              // 0 stands for "last day of the month".
              items: [for (var d = 1; d <= 28; d++) d, 0],
              selected: schedule.isLastDayOfMonth ? 0 : schedule.dayOfMonth,
              label: (d) =>
                  d == 0 ? loc(context).scheduledRebootLastDayOfMonth : '$d',
              onChanged: readOnly
                  ? null
                  : (d) => update(d == 0
                      ? schedule.copyWith(isLastDayOfMonth: true)
                      : schedule.copyWith(isLastDayOfMonth: false, dayOfMonth: d)),
            ),
            const AppGap.medium(),
          ],
          Wrap(
            spacing: Spacing.large2,
            runSpacing: Spacing.medium,
            children: [
              SizedBox(
                width: 160,
                child: AppDropdownButton<int>(
                  identifier: 'scheduled-reboot-hour',
                  title: loc(context).scheduledRebootHour,
                  items: [for (var h = 0; h < 24; h++) h],
                  selected: schedule.timeMinutes ~/ 60,
                  label: (h) => h.toString().padLeft(2, '0'),
                  onChanged: readOnly
                      ? null
                      : (h) => update(schedule.copyWith(
                          timeMinutes: h * 60 + schedule.timeMinutes % 60)),
                ),
              ),
              SizedBox(
                width: 160,
                child: AppDropdownButton<int>(
                  identifier: 'scheduled-reboot-minute',
                  title: loc(context).scheduledRebootMinute,
                  items: [for (var m = 0; m < 60; m++) m],
                  selected: schedule.timeMinutes % 60,
                  label: (m) => m.toString().padLeft(2, '0'),
                  onChanged: readOnly
                      ? null
                      : (m) => update(schedule.copyWith(
                          timeMinutes: (schedule.timeMinutes ~/ 60) * 60 + m)),
                ),
              ),
            ],
          ),
          const AppGap.small2(),
          AppText.bodySmall(loc(context).scheduledRebootRouterTimeNote),
        ],
      ),
    );
  }

  Widget _statusCard(ScheduledRebootState state) {
    final settings = state.settings;
    // Status describes what the router has saved, not unsaved edits.
    final saved = preservedState?.settings.schedule ?? settings.schedule;
    final texts = ScheduledRebootTexts(context);
    final detail = texts.outcomeDetail(settings);
    final cause = texts.cause(settings.lastRebootReason);
    Widget row(String title, String value) => AppSettingCard(
          title: title,
          description: value,
          showBorder: false,
          padding: EdgeInsets.zero,
        );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText.labelLarge(texts.summary(saved)),
          if (settings.source == ScheduledRebootSource.serviceProvider &&
              !state.isReadOnly)
            AppText.bodySmall(loc(context).scheduledRebootSetByProvider),
          const AppGap.medium(),
          if (saved.isEnabled) ...[
            row(
                loc(context).scheduledRebootNext,
                texts.routerLocal(settings.nextRebootLocalTime) ??
                    loc(context).scheduledRebootNextWaiting),
            const AppGap.small2(),
          ],
          if (settings.source != ScheduledRebootSource.none &&
              settings.lastChangedLocalTime != null) ...[
            row(loc(context).scheduledRebootLastChanged,
                texts.lastChanged(settings)),
            const AppGap.small2(),
          ],
          row(
              loc(context).scheduledRebootLastOutcome,
              [texts.outcome(settings), if (detail != null) detail]
                  .join('\n')),
          if (cause != null) ...[
            const AppGap.small2(),
            row(loc(context).scheduledRebootLastCause, cause),
          ],
        ],
      ),
    );
  }
}
