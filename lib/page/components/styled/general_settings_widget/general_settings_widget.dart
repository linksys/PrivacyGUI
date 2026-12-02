import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/constants/build_config.dart';
import 'package:privacy_gui/constants/url_links.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/page/components/styled/general_settings_widget/language_tile.dart';
import 'package:privacy_gui/page/components/styled/general_settings_widget/theme_mode_tile.dart';
import 'package:privacy_gui/page/components/styled/remote_assistance/end_remote_assistance_and_logout.dart';
import 'package:privacy_gui/providers/app_settings/app_settings_provider.dart';
import 'package:privacy_gui/providers/auth/_auth.dart';
import 'package:privacy_gui/route/router_provider.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/theme/material/color_tonal_palettes.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/buttons/popup_button.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';

class GeneralSettingsWidget extends ConsumerStatefulWidget {
  const GeneralSettingsWidget({super.key});

  @override
  ConsumerState<GeneralSettingsWidget> createState() =>
      _GeneralSettingsWidgetState();
}

class _GeneralSettingsWidgetState extends ConsumerState<GeneralSettingsWidget> {
  @override
  Widget build(BuildContext context) {
    final loginType =
        ref.watch(authProvider.select((state) => state.value?.loginType)) ??
            LoginType.none;
    final isRemote = loginType == LoginType.remote;

    return AppPopupButton(
      parent: shellNavigatorKey.currentContext,
      maxWidth: 240,
      button: Semantics(
        identifier: 'topbar-general-settings',
        label: 'general settings',
        child: Icon(
          isRemote ? Icons.support_agent : LinksysIcons.person,
          color: Color(neutralTonal.get(100)),
        ),
      ),
      borderRadius: const BorderRadius.all(Radius.circular(10)),
      builder: (controller) {
        final locale =
            ref.watch(appSettingsProvider.select((value) => value.locale));
        return Semantics(
          explicitChildNodes: true,
          child: Container(
            constraints: const BoxConstraints(minWidth: 200, maxWidth: 240),
            padding: const EdgeInsets.all(8.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: LanguageTile(
                    locale: locale ?? const Locale('en'),
                    onTap: () {
                      controller.close();
                    },
                    onSelected: (locale) {
                      final appSettings = ref.read(appSettingsProvider);

                      ref
                          .read(appSettingsProvider.notifier)
                          .update(appSettings.copyWith(locale: () => locale));
                    },
                  ),
                ),
                const AppGap.medium(),
                const Padding(
                  padding: EdgeInsets.all(Spacing.small2),
                  child: ThemeModeTile(),
                ),
                // const AppGap.medium(),
                // Padding(
                //   padding: const EdgeInsets.all(Spacing.small2),
                //   child: Semantics(
                //     identifier: 'general-settings-theme-color',
                //     label: 'themeColor',
                //     child: const ThemeColorTile(),
                //   ),
                // ),
                const AppGap.medium(),
                ..._displayAdditional(loginType, controller),
                FutureBuilder(
                    future: getVersion(),
                    initialData: '-',
                    builder: (context, data) {
                      return Semantics(
                        identifier: 'general-settings-version',
                        label: 'version',
                        child: AppText.bodySmall(
                          'version ${data.data}${BuildConfig.sourceRevisionSuffix}',
                        ),
                      );
                    }),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _displayAdditional(
      LoginType loginType, AppPopupButtonController controller) {
    final isRemote = loginType == LoginType.remote;
    if (loginType != LoginType.none) {
      return [
        // Padding(
        //   padding: const EdgeInsets.all(8.0),
        //   child: AppTextButton(
        //     loc(context).endUserLicenseAgreement,
        //     onTap: () {
        //       gotoOfficialWebUrl(linkEULA,
        //           locale: ref.read(appSettingsProvider).locale);
        //     },
        //   ),
        // ),
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: AppTextButton(
            loc(context).termsOfService,
            identifier: 'general-settings-terms',
            onTap: () {
              gotoOfficialWebUrl(linkTerms,
                  locale: ref.read(appSettingsProvider).locale);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: AppTextButton(
            loc(context).thirdPartyLicenses,
            identifier: 'general-settings-third-party-licenses',
            onTap: () {
              gotoOfficialWebUrl(linkThirdParty,
                  locale: ref.read(appSettingsProvider).locale);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: AppTextButton(
            loc(context).privacyAndSecurity,
            identifier: 'general-settings-privacy',
            onTap: () {
              gotoOfficialWebUrl(linkPrivacy,
                  locale: ref.read(appSettingsProvider).locale);
            },
          ),
        ),
        const Divider(
          thickness: 1,
        ),
        // const AppText.labelMedium('Router'),
        Padding(
          padding: const EdgeInsets.all(8.0),
          // One control whichever the login: a remote login's logout ends the
          // session first.
          child: AppTextButton(
            isRemote ? loc(context).endRemoteAssistance : loc(context).logout,
            identifier: 'general-settings-logout',
            color: Theme.of(context).colorScheme.error,
            onTap: isRemote
                ? () {
                    controller.close();
                    showSimpleAppDialog(
                      context,
                      title: loc(context).endRemoteAssistance,
                      content: AppText.bodyMedium(
                          loc(context).endRemoteAssistanceDesc),
                      actions: [
                        AppTextButton(
                          loc(context).cancel,
                          identifier: 'ra-end-cancel',
                          color: Theme.of(context).colorScheme.onSurface,
                          onTap: () {
                            context.pop();
                          },
                        ),
                        AppTextButton(
                          loc(context).ok,
                          identifier: 'ra-end-confirm',
                          color: Theme.of(context).colorScheme.error,
                          onTap: () async {
                            logger.i('[Auth]: The user manually end session');
                            context.pop();
                            await endRemoteAssistanceAndLogout(ref);
                          },
                        ),
                      ],
                    );
                  }
                : () {
                    logger.i('[Auth]: The user manually logs out');
                    ref.read(authProvider.notifier).logout();
                  },
          ),
        ),
        const AppGap.medium(),
      ];
    } else {
      return [];
    }
  }
}
