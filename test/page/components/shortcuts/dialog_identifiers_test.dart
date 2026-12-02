import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/page/components/shortcuts/dialogs.dart';

import '../../../common/di.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';

typedef _Show = Future<Object?> Function(BuildContext context, WidgetRef ref);

// E2E tests press the buttons of the dialogs.dart helpers by these identifiers
// (constitution 11.2). They are named by role, `dialog-positive`,
// `dialog-negative` and `dialog-ok`, so a caller that passes its own label
// passes nothing else (issue #1937, Rules). The dialogs that have a prefix of
// their own in issue #1937 name their buttons under it instead, such as
// `unsaved-alert-discard`.
void main() {
  mockDependencyRegister();

  late Future<Object?> result;

  /// Opens the dialog that [show] shows, on a login that may write.
  Future<void> open(WidgetTester tester, _Show show) async {
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      overrides: [accessPolicyProvider.overrideWithValue(AccessPolicy.full)],
      child: Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => result = show(context, ref),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// Why each of [ids] would not reach the DOM, null for one that would.
  Map<String, String?> problems(WidgetTester tester, List<String> ids) =>
      {for (final id in ids) id: identifierProblem(tester, id)};

  /// Opens [show]'s dialog, checks [ids], and presses [press] by its
  /// identifier; returns what the dialog answered.
  Future<Object?> pressIn(
    WidgetTester tester,
    _Show show, {
    required List<String> ids,
    required String press,
  }) async {
    final semantics = tester.ensureSemantics();
    await open(tester, show);
    final found = problems(tester, ids);
    await tester.tap(find.bySemanticsIdentifier(press));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();
    expect(found, {for (final id in ids) id: null});
    return result;
  }

  testWidgets('showSubmitAppDialog: dialog-positive submits', (tester) async {
    Future<Object?> submit(BuildContext context, WidgetRef ref) =>
        showSubmitAppDialog<String>(
          context,
          contentBuilder: (_, __, ___) => const Text('content'),
          event: () async => 'submitted',
        );
    const ids = ['dialog-negative', 'dialog-positive'];

    expect(await pressIn(tester, submit, ids: ids, press: 'dialog-positive'),
        'submitted');
    expect(await pressIn(tester, submit, ids: ids, press: 'dialog-negative'),
        isNull);
  });

  testWidgets('showSubmitAppDialog: a caller label keeps the role identifiers',
      (tester) async {
    Future<Object?> submit(BuildContext context, WidgetRef ref) =>
        showSubmitAppDialog<String>(
          context,
          negitiveLabel: 'Not now',
          positiveLabel: 'Apply',
          contentBuilder: (_, __, ___) => const Text('content'),
          event: () async => 'applied',
        );

    expect(
        await pressIn(tester, submit,
            ids: ['dialog-negative', 'dialog-positive'],
            press: 'dialog-positive'),
        'applied');
  });

  for (final (name, show) in <(String, _Show)>[
    (
      'showSimpleAppOkDialog',
      (context, _) => showSimpleAppOkDialog(context, content: const Text('x'))
    ),
    (
      'showMessageAppOkDialog',
      (context, _) => showMessageAppOkDialog(context, message: 'x')
    ),
  ]) {
    testWidgets('$name: dialog-ok closes it', (tester) async {
      await pressIn(tester, show, ids: ['dialog-ok'], press: 'dialog-ok');

      expect(find.byType(AlertDialog), findsNothing);
    });
  }

  for (final (name, show, negative, positive)
      in <(String, _Show, String, String)>[
    (
      'showUnsavedAlert',
      (context, _) => showUnsavedAlert(context),
      'unsaved-alert-go-back',
      'unsaved-alert-discard',
    ),
    (
      'showFactoryResetModal',
      (context, _) => showFactoryResetModal(context, false, false),
      'factory-reset-cancel',
      'factory-reset-confirm',
    ),
    (
      'showRebootModal',
      (context, _) => showRebootModal(context, false, false),
      'dialog-negative',
      'dialog-positive',
    ),
    (
      'showInstantPrivacyConfirmDialog',
      (context, _) => showInstantPrivacyConfirmDialog(context, true),
      'dialog-negative',
      'dialog-positive',
    ),
    (
      'showMacFilteringConfirmDialog',
      (context, _) => showMacFilteringConfirmDialog(context, true),
      'dialog-negative',
      'dialog-positive',
    ),
  ]) {
    testWidgets('$name: $positive answers true, $negative nothing',
        (tester) async {
      final ids = [negative, positive];

      expect(await pressIn(tester, show, ids: ids, press: positive), isTrue);
      expect(await pressIn(tester, show, ids: ids, press: negative), isNull);
    });
  }

  // Their buttons do something other than answer, so they are only found.
  for (final (name, show, id) in <(String, _Show, String)>[
    (
      'showRouterNotFoundAlert',
      (context, ref) => showRouterNotFoundAlert(context, ref),
      'router-not-found-try-again',
    ),
    (
      'showRedirectNewIpAlert',
      (context, ref) => showRedirectNewIpAlert(context, ref, '10.0.0.1'),
      'redirect-new-ip-redirect',
    ),
  ]) {
    testWidgets('$name: its button is $id', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, show);
      final problem = identifierProblem(tester, id);
      semantics.dispose();

      expect(problem, isNull);
    });
  }
}
