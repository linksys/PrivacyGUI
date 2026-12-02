import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/instant_device/_instant_device.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_device_list_provider.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_provider.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_state.dart';
import 'package:privacy_gui/page/instant_privacy/views/instant_privacy_view.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/_index.dart';
import '../../../test_data/instant_privacy_test_data.dart';

/// An allowed device, by its MAC.
const _phone = DeviceListItem(
  deviceId: 'd1',
  name: 'Phone',
  macAddress: 'A4:83:E7:0B:1C:2D',
  isOnline: true,
);

// E2E tests locate the page's controls by these (constitution 11.2, 11.3): a
// device's delete by its MAC, through deviceIdentifierKey.
void main() {
  late MockInstantPrivacyNotifier notifier;

  mockDependencyRegister();

  setUp(() {
    notifier = MockInstantPrivacyNotifier();
    when(notifier.doPolling()).thenAnswer((_) async {});
  });

  /// The page with the filter on, viewed from [myMac].
  Future<void> pumpPage(WidgetTester tester, {String? myMac}) async {
    final on = InstantPrivacyState.fromMap(instantPrivacyOnState);
    final state =
        on.copyWith(settings: on.settings.copyWith(myMac: myMac ?? ''));
    when(notifier.build()).thenReturn(state);
    when(notifier.fetch()).thenAnswer((_) async => state);
    when(notifier.save()).thenAnswer((_) async => state);
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      overrides: [
        instantPrivacyProvider.overrideWith(() => notifier),
        instantPrivacyDeviceListProvider.overrideWith((ref) => [_phone]),
      ],
      child: const InstantPrivacyView(),
    ));
    await tester.pumpAndSettle();
  }

  Map<String, String?> problemsOf(WidgetTester tester, List<String> ids) =>
      {for (final id in ids) id: identifierProblem(tester, id)};

  testWidgets('a device is deleted from its dialog\'s confirm button',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final page = problemsOf(tester, [
      'instant-privacy-enable',
      'instant-privacy-refresh',
      'instant-privacy-remove-a483e70b1c2d',
    ]);
    await tester
        .tap(find.bySemanticsIdentifier('instant-privacy-remove-a483e70b1c2d'));
    await tester.pumpAndSettle();
    final dialog = problemsOf(tester,
        ['instant-privacy-remove-cancel', 'instant-privacy-remove-confirm']);
    await tester
        .tap(find.bySemanticsIdentifier('instant-privacy-remove-confirm'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(page.values, everyElement(isNull), reason: '$page');
    expect(dialog.values, everyElement(isNull), reason: '$dialog');
    verify(notifier.removeSelection(['A4:83:E7:0B:1C:2D'])).called(1);
  });

  testWidgets('the device viewing the page gets an ok button only',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, myMac: 'A4:83:E7:0B:1C:2D');

    await tester
        .tap(find.bySemanticsIdentifier('instant-privacy-remove-a483e70b1c2d'));
    await tester.pumpAndSettle();
    final ok = identifierProblem(tester, 'instant-privacy-remove-ok');
    await tester.tap(find.bySemanticsIdentifier('instant-privacy-remove-ok'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(ok, isNull);
    verifyNever(notifier.removeSelection(any));
  });
}
