import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/pwa/pwa_install_service.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/pwa/ios_install_instruction_sheet.dart';
import 'package:privacy_gui/page/components/pwa/mac_safari_install_instruction_sheet.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';

class InstallPromptBanner extends ConsumerWidget {
  const InstallPromptBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only show on Web - logic handled by provider state (PwaMode.none if not web)
    // Every model offers it; the provider has no model check (#1975)
    final mode = ref.watch(pwaInstallServiceProvider);
    final pwaNotifier = ref.read(pwaInstallServiceProvider.notifier);

    if (mode == PwaMode.none) {
      return const SizedBox.shrink();
    }

    return Container(
      color: Theme.of(context).colorScheme.primary,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            const Icon(Icons.install_mobile, color: Colors.white),
            const AppGap.small3(),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText.titleMedium(
                    loc(context).pwaGetTheApp,
                    color: Colors.white,
                    // fontWeight: FontWeight.bold is default for titleMedium or close to it
                  ),
                  AppText.bodySmall(
                    loc(context).pwaInstallDescription,
                    color: Colors.white70,
                  ),
                ],
              ),
            ),
            AppFilledButton(
              loc(context).pwaInstallButton,
              key: const Key('pwa_install_button'),
              identifier: 'pwa-install-start',
              color: Colors.white.withValues(alpha: 0.2),
              // From the theme, so the label keeps the app's font: a style
              // with no font family is drawn in the web engine's fallback
              // font. The colour is the button's foreground, which a
              // FilledButton applies over the style's own (#1975).
              textStyle: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
              onTap: () {
                switch (mode) {
                  case PwaMode.ios:
                    showModalBottomSheet(
                      context: context,
                      useRootNavigator: false,
                      builder: (c) => const IosInstallInstructionSheet(),
                    );
                    break;
                  case PwaMode.mac:
                    showModalBottomSheet(
                      context: context,
                      useRootNavigator: false,
                      builder: (c) => const MacSafariInstallInstructionSheet(),
                    );
                    break;
                  case PwaMode.native:
                    pwaNotifier.promptInstall();
                    break;
                  case PwaMode.none:
                    break;
                }
              },
            ),
            const AppGap.small2(),
            AppIconButton(
              icon: Icons.close,
              identifier: 'pwa-install-dismiss',
              color: Colors.white70,
              onTap: () {
                pwaNotifier.dismiss();
              },
              padding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
    );
  }
}
