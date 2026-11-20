import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/advanced_settings/schedules/providers/scheduled_reboot_provider.dart';
import 'package:privacy_gui/page/advanced_settings/schedules/views/scheduled_reboot_texts.dart';
import 'package:privacy_gui/page/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/page/components/styled/styled_page_view.dart';
import 'package:privacy_gui/page/components/views/arguments_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/card/setting_card.dart';

/// The Schedules page under Advanced Settings: a home for time-based actions
/// (REQ-3). Scheduled reboot is its first item; more schedule types can be
/// added here as further items.
class SchedulesView extends ArgumentsConsumerStatefulView {
  const SchedulesView({super.key, super.args});

  @override
  ConsumerState<SchedulesView> createState() => _SchedulesViewState();
}

class _SchedulesViewState extends ConsumerState<SchedulesView> {
  @override
  void initState() {
    super.initState();
    doSomethingWithSpinner(
        context, ref.read(scheduledRebootProvider.notifier).fetch(true));
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(scheduledRebootProvider).settings;
    final texts = ScheduledRebootTexts(context);
    final next = settings.schedule.isEnabled
        ? texts.routerLocal(settings.nextRebootLocalTime)
        : null;
    return StyledAppPageView(
      title: loc(context).schedules,
      child: (context, constraints) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppSettingCard(
              title: loc(context).scheduledReboot,
              description: [
                texts.summary(settings.schedule),
                if (next != null) '${loc(context).scheduledRebootNext}: $next',
              ].join('\n'),
              trailing: const Icon(LinksysIcons.chevronRight),
              onTap: () => context.goNamed(RouteNamed.settingsScheduledReboot),
            ),
          ],
        ),
      ),
    );
  }
}
