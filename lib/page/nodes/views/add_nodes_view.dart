// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/page/components/widgets/write_guard.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_state.dart';
import 'package:privacy_gui/core/utils/devices.dart';
import 'package:privacy_gui/core/utils/icon_rules.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/components/shared_widgets.dart';
import 'package:privacy_gui/page/nodes/providers/add_nodes_state.dart';
import 'package:privacygui_widgets/theme/_theme.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/bullet_list/bullet_list.dart';
import 'package:privacygui_widgets/widgets/bullet_list/bullet_style.dart';
import 'package:privacygui_widgets/widgets/card/node_list_card.dart';
import 'package:privacygui_widgets/widgets/dialogs/multiple_page_alert_dialog.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';
import 'package:privacygui_widgets/widgets/page/layout/basic_layout.dart';
import 'package:privacygui_widgets/widgets/progress_bar/full_screen_spinner.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/styled/styled_page_view.dart';
import 'package:privacy_gui/page/components/views/arguments_view.dart';
import 'package:privacy_gui/page/nodes/providers/add_nodes_exception.dart';
import 'package:privacy_gui/page/nodes/providers/add_nodes_provider.dart';
import 'package:privacy_gui/page/nodes/views/light_different_color_modal.dart';
import 'package:privacy_gui/page/nodes/views/light_info_tile.dart';
import 'package:privacy_gui/page/components/shortcuts/snack_bar.dart';

class AddNodesView extends ArgumentsConsumerStatefulView {
  const AddNodesView({
    Key? key,
    super.args,
  }) : super(key: key);

  @override
  ConsumerState<AddNodesView> createState() => _AddNodesViewState();
}

class _AddNodesViewState extends ConsumerState<AddNodesView> {
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    ref.read(addNodesProvider.notifier).getAutoOnboardingSettings();
  }

  @override
  void dispose() {
    super.dispose();
    _controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addNodesProvider);
    if (state.isLoading) {
      final message = _getLoadingMessages(state.loadingMessage ?? '');
      return AppFullScreenSpinner(
        title: message.$1,
        text: message.$2,
      );
    } else {
      if (state.onboardingProceed != null) {
        return _resultView(state);
      } else {
        return _contentView();
      }
    }
  }

  bool get _isFromPnp => widget.args['callback'] != null;

  Widget _resultView(AddNodesState state) {
    return StyledAppPageView(
      scrollable: true,
      title: loc(context).addNodes,
      hideTopbar: _isFromPnp,
      child: (context, constraints) => AppBasicLayout(
          content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Spacing.small1,
            children: [
              AppText.bodyMedium(loc(context).pnpYourNetworkDesc),
              AppTextButton.noPadding(
                loc(context).refresh,
                identifier: 'add-nodes-refresh',
                onTap: () {
                  logger.d('[AddNodes]: Start to refresh the children list');
                  ref.read(addNodesProvider.notifier).startRefresh();
                },
              ),
            ],
          ),
          const AppGap.medium(),
          if (state.addedNodes?.isEmpty == true)
            AppStyledText.link(
              loc(context).addNodesNoNodesFound,
              key: const ValueKey('troubleshoot'),
              identifier: 'add-nodes-troubleshoot',
              defaultTextStyle: Theme.of(context)
                  .textTheme
                  .bodyMedium!
                  .copyWith(color: Theme.of(context).colorScheme.error),
              color: Theme.of(context).colorScheme.primary,
              tags: const ['l'],
              callbackTags: {
                'l': (String? text, Map<String?, String?> attrs) {
                  _showTroubleshootNoNodesFoundModal();
                }
              },
            ),
          const AppGap.medium(),
          Column(
            children: [
              if (state.addedNodes?.isNotEmpty ?? false)
                ...state.childNodes?.map((e) {
                      final node = LinksysDevice.fromMap(e.toMap());
                      return AppNodeListCard(
                          leading: CustomTheme.of(context).getRouterImage(
                              routerIconTestByModel(
                                  modelNumber: node.modelNumber ?? ''),
                              false),
                          title: e.getDeviceLocation(),
                          trailing: SharedWidgets.resolveSignalStrengthIcon(
                            context,
                            node.signalDecibels ?? 0,
                            isOnline: node.isOnline(),
                            isWired: node.getConnectionType() ==
                                DeviceConnectionType.wired,
                          ));
                    }).expandIndexed((index, element) sync* {
                      yield element;
                      yield const AppGap.medium();
                    }).toList() ??
                    []
            ],
          ),
          const AppGap.medium(),
          WriteGuard(
            child: AppTextButton.noPadding(
              loc(context).tryAgain,
              // It starts the search again, as the intro's Next does.
              identifier: 'add-nodes-start',
              onTap: () async {
                logger.d('[AddNodes]: Retry to search for more nodes');
                try {
                  await ref
                      .read(addNodesProvider.notifier)
                      .startAutoOnboarding();
                } on ExceptionSmartConnectTimeout {
                  if (context.mounted) {
                    showFailedSnackBar(context, loc(context).generalError);
                  }
                } catch (e) {
                  logger.e('[AddNodes]: Retry failed with error: $e');
                  if (context.mounted) {
                    showFailedSnackBar(context, loc(context).generalError);
                  }
                }
              },
            ),
          ),
          const AppGap.large3(),
          AppFilledButton(
            loc(context).next,
            identifier: 'add-nodes-done',
            onTap: () {
              final callback = widget.args['callback'] as VoidCallback?;
              if (callback != null) {
                callback.call();
                context.pop(state.addedNodes?.isNotEmpty ?? false);
              } else {
                context.pop(state.addedNodes?.isNotEmpty ?? false);
              }
            },
          )
        ],
      )),
    );
  }

  Widget _contentView() {
    return StyledAppPageView(
      scrollable: true,
      title: loc(context).addNodes,
      hideTopbar: _isFromPnp,
      child: (context, constraints) => AppBasicLayout(
          content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppStyledText.bold(loc(context).addNodesDesc,
              defaultTextStyle: Theme.of(context).textTheme.bodyMedium!,
              tags: const ['b']),
          const AppGap.large2(),
          SvgPicture(
            CustomTheme.of(context).images.imgAddNodes,
            semanticsLabel: 'add nodes image',
          ),
          LightInfoImageTile(
              image:
                  SvgPicture(CustomTheme.of(context).images.nodeLightSolidBlue),
              content: AppStyledText.bold(loc(context).addNodesSolidBlueDesc,
                  defaultTextStyle: Theme.of(context).textTheme.bodyMedium!,
                  tags: const ['b'])),
          const AppGap.medium(),
          AppTextButton.noPadding(
            key: const ValueKey('differentColorModal'),
            loc(context).addNodesLightDifferentColor,
            identifier: 'add-nodes-light-different-color',
            onTap: () {
              _showLightDifferentColorModal();
            },
          ),
          const AppGap.large3(),
          WriteGuard(
            child: AppFilledButtonWithLoading(
              loc(context).next,
              identifier: 'add-nodes-start',
              onTap: () async {
                logger.d('[AddNodes]: Start to search for more nodes');
                try {
                  await ref
                      .read(addNodesProvider.notifier)
                      .startAutoOnboarding();
                } on ExceptionSmartConnectTimeout {
                  if (context.mounted) {
                    showFailedSnackBar(context, loc(context).generalError);
                  }
                } catch (e) {
                  logger.e(
                      '[AddNodes]: Start auto onboarding failed with error: $e');
                  if (context.mounted) {
                    showFailedSnackBar(context, loc(context).generalError);
                  }
                }
              },
            ),
          )
        ],
      )),
    );
  }

  _showTroubleshootNoNodesFoundModal() {
    showDialog(
        context: context,
        builder: (context) {
          return MultiplePagesAlertDialog(
            identifier: 'add-nodes-no-nodes-found',
            onClose: () {
              context.pop();
            },
            pages: [
              MultipleAlertDialogPage(
                  title: loc(context).modalTroubleshootNoNodesFound,
                  buttonText: loc(context).close,
                  contentBuilder: (context, controller, index) {
                    return Container(
                      constraints: const BoxConstraints(maxWidth: 312),
                      child: AppBulletList(
                          style: AppBulletStyle.number,
                          itemSpacing: 24,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppText.bodyMedium(loc(context)
                                    .modalTroubleshootNoNodesFoundDesc1),
                                const AppGap.medium(),
                                AppTextButton.noPadding(
                                  loc(context).addNodesLightDifferentColor,
                                  identifier:
                                      'add-nodes-no-nodes-found-light-different-color',
                                  onTap: () {
                                    controller.goTo(index + 1);
                                  },
                                )
                              ],
                            ),
                            AppText.bodyMedium(loc(context)
                                .modalTroubleshootNoNodesFoundDesc2),
                          ]),
                    );
                  }),
              MultipleAlertDialogPage(
                  title: loc(context).addNodesLightDifferentColor,
                  buttonText: loc(context).back,
                  contentBuilder: (BuildContext context,
                          MultiplePagesAlertDialogController controller,
                          int current) =>
                      const LightDifferentColorModal()),
            ],
          );
        });
  }

  _showLightDifferentColorModal() {
    showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            actions: [
              AppTextButton.noPadding(
                loc(context).close,
                identifier: 'add-nodes-light-different-color-close',
                onTap: () {
                  context.pop();
                },
              )
            ],
            title:
                AppText.headlineSmall(loc(context).addNodesLightDifferentColor),
            content: Container(
              constraints: const BoxConstraints(maxWidth: 312),
              child: const LightDifferentColorModal(),
            ),
          );
        });
  }

  (String, String) _getLoadingMessages(String key) {
    return switch (key) {
      'searching' => (
          loc(context).addNodesSearchingNodes,
          loc(context).addNodesSearchingNodesDesc
        ),
      'onboarding' => (
          loc(context).addNodesOnboardingNodes,
          loc(context).addNodesOnboardingNodesDesc,
        ),
      _ => (
          loc(context).addNodesSearchingNodes,
          loc(context).addNodesSearchingNodesDesc
        )
    };
  }
}
