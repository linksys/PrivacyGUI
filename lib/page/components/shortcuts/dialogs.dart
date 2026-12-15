import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/polling_provider.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/providers/redirection/redirection_provider.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/bullet_list/bullet_list.dart';
import 'package:privacygui_widgets/widgets/progress_bar/spinner.dart';

const kDefaultDialogWidth = 328.0;

Future<T?> doSomethingWithSpinner<T>(
  BuildContext context,
  Future<T> task, {
  Widget? icon,
  Widget? loadingWidget,
  String? title,
  TextAlign? titleTextAlign,
  List<String>? messages,
  Duration? period,
}) async {
  NavigatorState? navigator;
  // The spinner's own route, held so that it is the one taken away when the task
  // ends. Popping whatever is on top came to the same thing until #1419 gave the
  // app a dialog that arrives on its own - the background router-not-found alert
  // - and in #1683 the spinner closed that alert instead and stayed up for good.
  Route<void>? spinner;
  final completer = Completer();
  Future.delayed(Duration.zero, () {
    try {
      navigator = Navigator.of(context, rootNavigator: true);
      spinner = _spinnerDialogRoute(
        context,
        navigator!,
        _spinnerDialogBuilder(
          title: title,
          titleTextAlign: titleTextAlign,
          icon: icon,
          loadingWidget: loadingWidget,
          messages: messages ?? [loc(context).processing],
          period: period,
        ),
      );
      navigator!.push(spinner!);
    } catch (e) {
      logger.w('Could not show spinner dialog: $e');
    }
    completer.complete();
  });

  await completer.future;
  await Future.delayed(Duration(milliseconds: 100));
  return task.then((value) {
    return value;
  }).onError((error, stackTrace) {
    throw error ?? '';
  }).whenComplete(() {
    final route = spinner;
    // Already gone if the caller took it away itself.
    if (route == null || !route.isActive) {
      return;
    }
    try {
      if (route.isCurrent) {
        navigator?.pop();
      } else {
        // Something was pushed over it while the task ran, and is still there for
        // a reason of its own.
        navigator?.removeRoute(route);
      }
    } catch (e) {
      logger.w('doSomethingWithSpinner failed to take its spinner away: $e');
    }
  });
}

/// The route [showDialog] would push for [builder], built here so that the
/// caller keeps hold of it - [showDialog] hands back only the route's result.
DialogRoute<void> _spinnerDialogRoute(
  BuildContext context,
  NavigatorState navigator,
  WidgetBuilder builder,
) {
  return DialogRoute<void>(
    context: context,
    builder: builder,
    barrierColor: DialogTheme.of(context).barrierColor ??
        Theme.of(context).dialogTheme.barrierColor ??
        Colors.black54,
    barrierDismissible: false,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  );
}

Future<T?> showAppSpinnerDialog<T>(
  BuildContext context, {
  Widget? icon,
  String? title,
  TextAlign? titleTextAlign,
  Widget? loadingWidget,
  double? width,
  List<String> messages = const [],
  Duration? period,
  List<Widget>? actions = const [],
}) {
  return showDialog<T?>(
    context: context,
    barrierDismissible: false,
    builder: _spinnerDialogBuilder(
      icon: icon,
      title: title,
      titleTextAlign: titleTextAlign,
      loadingWidget: loadingWidget,
      width: width,
      messages: messages,
      period: period,
      actions: actions,
    ),
  );
}

WidgetBuilder _spinnerDialogBuilder({
  Widget? icon,
  String? title,
  TextAlign? titleTextAlign,
  Widget? loadingWidget,
  double? width,
  List<String> messages = const [],
  Duration? period,
  List<Widget>? actions = const [],
}) {
  return (context) {
    return StatefulBuilder(builder: (context, setState) {
      int currentIndex = 0;
      final stream = messages.isEmpty
          ? const Stream<String>.empty()
          : Stream.periodic(period ?? const Duration(seconds: 3))
              .map((_) => messages[currentIndex++ % messages.length]);

      return StreamBuilder<String>(
          stream: stream,
          initialData: messages.firstOrNull,
          builder: (context, snapshot) {
            return AlertDialog(
              icon: icon,
              title: title != null
                  ? SizedBox(
                      width: width ?? kDefaultDialogWidth,
                      child: AppText.titleLarge(
                        title,
                        textAlign: titleTextAlign,
                      ))
                  : null,
              content: SizedBox(
                width: width ?? kDefaultDialogWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    loadingWidget ?? const AppSpinner(),
                    if (snapshot.hasData) AppText.labelLarge(snapshot.data!)
                  ],
                ),
              ),
              actions: actions,
            );
          });
    });
  };
}

Future<T?> showSubmitAppDialog<T>(
  BuildContext context, {
  Widget? icon,
  String? title,
  required Widget Function(BuildContext, StateSetter, void Function())
      contentBuilder,
  Widget? loadingWidget,
  double? width,
  String? negitiveLabel,
  String? positiveLabel,
  bool Function()? checkPositiveEnabled,
  bool scrollable = false,
  bool useRootNavigator = true,
  required Future<T> Function() event,
  void Function(Object? error, StackTrace stackTrace)? onError,
}) {
  bool isLoading = false;
  return showDialog<T?>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: false,
    builder: (context) {
      return StatefulBuilder(builder: (context, setState) {
        void onSubmit() {
          setState(() {
            isLoading = true;
          });
          event.call().then((value) {
            setState(() {
              isLoading = false;
            });
            context.pop(value);
          }).onError((error, stackTrace) {
            logger.e('submit app error: $error', stackTrace: stackTrace);
            setState(() {
              isLoading = false;
            });
            onError?.call(error, stackTrace);
          });
        }

        return AlertDialog(
          icon: icon,
          title: title != null
              ? SizedBox(
                  width: width ?? kDefaultDialogWidth,
                  child: AppText.titleLarge(title))
              : null,
          scrollable: scrollable,
          content: SizedBox(
              width: width ?? kDefaultDialogWidth,
              child: switch (isLoading) {
                true => loadingWidget ?? const AppSpinner(),
                false => contentBuilder(context, setState, onSubmit),
              }),
          actions: isLoading
              ? []
              : [
                  // By role, not by label: a caller that passes its own
                  // label passes nothing else (issue #1937, Rules).
                  AppTextButton(
                    negitiveLabel ?? loc(context).cancel,
                    identifier: 'dialog-negative',
                    color: Theme.of(context).colorScheme.onSurface,
                    onTap: () {
                      context.pop();
                    },
                  ),
                  AppTextButton(
                    positiveLabel ?? loc(context).save,
                    identifier: 'dialog-positive',
                    onTap: checkPositiveEnabled?.call() ?? true
                        ? () {
                            onSubmit();
                          }
                        : null,
                  )
                ],
        );
      });
    },
  );
}

Future<T?> showSimpleAppDialog<T>(
  BuildContext context, {
  bool dismissible = true,
  Widget? icon,
  String? title,
  Widget? content,
  bool scrollable = false,
  bool useRootNavigator = true,
  List<Widget>? actions,
  double? width,
}) {
  return showDialog<T?>(
    context: context,
    barrierDismissible: dismissible,
    useRootNavigator: useRootNavigator,
    builder: (context) {
      return AlertDialog(
        semanticLabel: title,
        scrollable: scrollable,
        icon: icon,
        title: title != null
            ? SizedBox(
                width: width ?? kDefaultDialogWidth,
                child: AppText.titleLarge(title))
            : null,
        content: SizedBox(width: width ?? kDefaultDialogWidth, child: content),
        actions: actions,
      );
    },
  );
}

Future<T?> showSimpleAppOkDialog<T>(
  BuildContext context, {
  bool dismissible = true,
  bool scrollable = false,
  bool useRootNavigator = true,
  Widget? icon,
  String? title,
  Widget? content,
  double? width,
  String? okLabel,
}) {
  return showSimpleAppDialog<T?>(
    context,
    title: title,
    dismissible: dismissible,
    scrollable: scrollable,
    useRootNavigator: useRootNavigator,
    content: content,
    icon: icon,
    width: width,
    actions: [
      AppTextButton(
        okLabel ?? loc(context).ok,
        identifier: 'dialog-ok',
        onTap: () {
          context.pop();
        },
      )
    ],
  );
}

Future<T?> showMessageAppDialog<T>(
  BuildContext context, {
  bool dismissible = true,
  bool scrollable = false,
  bool useRootNavigator = true,
  Widget? icon,
  String? title,
  required String message,
  List<Widget>? actions,
  double? width,
}) {
  return showSimpleAppDialog<T?>(
    context,
    dismissible: dismissible,
    scrollable: scrollable,
    useRootNavigator: useRootNavigator,
    width: width,
    icon: icon,
    title: title,
    content: AppText.bodyMedium(message),
    actions: actions,
  );
}

Future<T?> showMessageAppOkDialog<T>(
  BuildContext context, {
  bool dismissible = true,
  bool scrollable = false,
  bool useRootNavigator = true,
  Widget? icon,
  String? title,
  String? message,
  String? okLabel,
  double? width,
}) {
  return showSimpleAppDialog<T?>(
    context,
    dismissible: dismissible,
    scrollable: scrollable,
    useRootNavigator: useRootNavigator,
    title: title,
    icon: icon,
    content: AppText.bodyMedium(message ?? ''),
    width: width,
    actions: [
      AppTextButton(
        okLabel ?? loc(context).ok,
        identifier: 'dialog-ok',
        onTap: () {
          context.pop();
        },
      )
    ],
  );
}

Future<T?> showSpinnerDialog<T>(BuildContext context) {
  return showSimpleAppDialog<T?>(context,
      dismissible: false, content: const AppSpinner());
}

/// Asks whether to discard unsaved edits; true means discard.
///
/// A login that may not write could never save them, so there is nothing to
/// ask: the edits are discarded without the prompt (#1637).
Future<bool?> showUnsavedAlert(BuildContext context,
    {String? title, String? message}) {
  if (!ProviderScope.containerOf(context, listen: false)
      .read(accessPolicyProvider)
      .canWrite) {
    return Future.value(true);
  }
  return showMessageAppDialog<bool>(
    context,
    title: title ?? loc(context).unsavedChangesTitle,
    message: message ?? loc(context).unsavedChangesDesc,
    actions: [
      AppTextButton(
        loc(context).goBack,
        identifier: 'unsaved-alert-go-back',
        color: Theme.of(context).colorScheme.onSurface,
        onTap: () {
          context.pop();
        },
      ),
      AppTextButton(
        loc(context).discardChanges,
        identifier: 'unsaved-alert-discard',
        color: Theme.of(context).colorScheme.error,
        onTap: () {
          context.pop(true);
        },
      ),
    ],
  );
}

int _routerNotFoundAlertsOnScreen = 0;

/// Whether a router-not-found alert is on screen already.
///
/// Read by the background trigger in the app root container, so a failing poll never
/// stacks a second copy on top of one a deliberate flow has already raised. The
/// deliberate callers pointedly do not consult it: several of them pop a spinner
/// from their `onComplete`, so suppressing their alert would leave that spinner
/// up for good.
bool get isRouterNotFoundAlertShowing => _routerNotFoundAlertsOnScreen > 0;

Future<T?> showRouterNotFoundAlert<T>(BuildContext context, WidgetRef ref,
    {FutureOr<T?> Function()? onComplete}) {
  logger.d('[RouterNotFound] show Router not found alert');
  // Counted only once the route is really on its way up: showDialog throws
  // synchronously when there is no navigator to push onto, and a count raised
  // for an alert that never appeared would suppress every later one for the rest
  // of the session.
  final dialog = showSimpleAppDialog<T>(context,
      dismissible: false,
      // Taller than a short window (#1802).
      scrollable: true,
      title: loc(context).routerNotFound,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText.bodyLarge(loc(context).notConnectedToRouter),
          const AppGap.medium(),
          AppBulletList(children: [
            AppText.bodySmall(loc(context).routerNotFoundDesc1),
            AppText.bodySmall(loc(context).routerNotFoundDesc2),
            AppText.bodySmall(loc(context).routerNotFoundDesc3),
          ])
        ],
      ),
      actions: [
        AppFilledButtonWithLoading(
          loc(context).tryAgain,
          identifier: 'router-not-found-try-again',
          onTap: () async {
            await ref
                .read(dashboardManagerProvider.notifier)
                .checkRouterIsBack()
                .then((_) {
              logger.d('[RouterNotFound] Found!');
              return onComplete?.call();
            }).then((value) {
              ref.read(pollingProvider.notifier).startPolling();
              context.pop(value);
            }).onError((_, __) {
              logger.d('[RouterNotFound] Try again failed');
            });
          },
        ),
      ]);
  _routerNotFoundAlertsOnScreen++;
  return dialog.whenComplete(() {
    _routerNotFoundAlertsOnScreen--;
  });
}

Future<T?> showRedirectNewIpAlert<T>(
    BuildContext context, WidgetRef ref, String ip) {
  logger.d('[RedirectNewIpAlert] show Redirect new IP alert');
  return showSimpleAppDialog<T>(context,
      dismissible: false,
      title: loc(context).redirect,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText.bodyLarge(loc(context).redirectDescription(ip)),
        ],
      ),
      actions: [
        AppFilledButton(
          loc(context).redirect,
          identifier: 'redirect-new-ip-redirect',
          onTap: () {
            ref.read(redirectionProvider.notifier).state = 'https://$ip';
          },
        ),
      ]);
}

Future<bool?> showFactoryResetModal(
    BuildContext context, bool isParent, isLast) {
  final type = isParent
      ? 'Master'
      : isLast
          ? 'Last'
          : 'Child';

  return showMessageAppDialog<bool>(context,
      icon: Icon(
        LinksysIcons.resetWrench,
        color: Theme.of(context).colorScheme.error,
        size: 42,
      ),
      message: loc(context).factoryResetDesc,
      title: type == 'Master'
          ? loc(context).factoryResetParentTitle
          : type == 'Child'
              ? loc(context).factoryResetChildTitle
              : loc(context).factoryResetTitle,
      actions: [
        AppTextButton(
          loc(context).cancel,
          identifier: 'factory-reset-cancel',
          onTap: () {
            context.pop();
          },
        ),
        AppTextButton(
          isLast
              ? loc(context).factoryResetOkSingle
              : loc(context).factoryResetOk,
          identifier: 'factory-reset-confirm',
          color: Theme.of(context).colorScheme.error,
          onTap: () {
            context.pop(true);
          },
        ),
      ]);
}

Future<bool?> showRebootModal(
    BuildContext context, bool isParent, bool isLast) {
  final type = isParent
      ? 'Master'
      : isLast
          ? 'Last'
          : 'Child';

  return showMessageAppDialog<bool>(context,
      icon: Icon(
        LinksysIcons.restartAlt,
        color: Theme.of(context).colorScheme.error,
        size: 42,
      ),
      message: type == 'Master'
          ? loc(context).menuRestartNetworkMessage
          : type == 'Last'
              ? loc(context).menuRestartNetworkLastMessage
              : loc(context).menuRestartNetworkChildMessage,
      title: type == 'Master'
          ? loc(context).rebootParentTitle
          : type == 'Last'
              ? loc(context).rebootUnit
              : loc(context).rebootChildTitle,
      actions: [
        AppTextButton(
          loc(context).cancel,
          identifier: 'dialog-negative',
          onTap: () {
            context.pop();
          },
        ),
        AppTextButton(
          isLast ? loc(context).rebootOkSingle : loc(context).rebootOk,
          identifier: 'dialog-positive',
          color: Theme.of(context).colorScheme.error,
          onTap: () {
            context.pop(true);
          },
        ),
      ]);
}

Future showMLOCapableModal(BuildContext context) {
  return showMessageAppOkDialog(context,
      title: loc(context).mlo,
      message:
          '${loc(context).mloCapableModalDesc1}\n\n${loc(context).mloCapableModalDesc2}');
}

Future<bool?> showInstantPrivacyConfirmDialog(
    BuildContext context, bool enable) {
  return showSimpleAppDialog<bool>(
    context,
    dismissible: false,
    title: enable
        ? loc(context).turnOnInstantPrivacy
        : loc(context).turnOffInstantPrivacy,
    content: AppText.bodyMedium(enable
        ? loc(context).instantPrivacyDescription
        : loc(context).turnOffInstantPrivacyDesc),
    actions: [
      AppTextButton(
        loc(context).cancel,
        identifier: 'dialog-negative',
        color: Theme.of(context).colorScheme.onSurface,
        onTap: () {
          context.pop();
        },
      ),
      AppTextButton(
        enable ? loc(context).turnOn : loc(context).turnOff,
        identifier: 'dialog-positive',
        color: Theme.of(context).colorScheme.primary,
        onTap: () {
          context.pop(true);
        },
      ),
    ],
  );
}

Future<bool?> showMacFilteringConfirmDialog(BuildContext context, bool enable) {
  return showSimpleAppDialog<bool>(
    context,
    dismissible: false,
    title: enable
        ? loc(context).turnOnMacFiltering
        : loc(context).turnOffMacFiltering,
    content: AppText.bodyMedium(enable
        ? loc(context).turnOnMacFilteringDesc
        : loc(context).turnOffMacFilteringDesc),
    actions: [
      AppTextButton(
        loc(context).cancel,
        identifier: 'dialog-negative',
        color: Theme.of(context).colorScheme.onSurface,
        onTap: () {
          context.pop();
        },
      ),
      AppTextButton(
        enable ? loc(context).turnOn : loc(context).turnOff,
        identifier: 'dialog-positive',
        color: Theme.of(context).colorScheme.primary,
        onTap: () {
          context.pop(true);
        },
      ),
    ],
  );
}
