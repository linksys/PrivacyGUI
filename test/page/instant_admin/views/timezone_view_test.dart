import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/instant_admin/providers/timezone_provider.dart';
import 'package:privacy_gui/page/instant_admin/providers/timezone_state.dart';
import 'package:privacy_gui/page/instant_admin/views/timezone_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/timezone_notifier_mocks.dart';
import '../../../test_data/timezone_test_state.dart';

final _kebabCase = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

void main() {
  group('timezoneIdentifierKey', () {
    test('is the router\'s timezone ID in kebab case', () {
      expect(timezoneIdentifierKey('SGT-8-NO-DST'), 'sgt-8-no-dst');
      expect(timezoneIdentifierKey('PST8'), 'pst8');
      expect(timezoneIdentifierKey('IST-05:30-NO-DST'), 'ist-05-30-no-dst');
      expect(timezoneIdentifierKey('NST03:30'), 'nst03-30');
    });

    test('is kebab case and tells every supported timezone apart', () {
      final keys = TimezoneState.fromMap(timezoneTestState)
          .supportedTimezones
          .map((timezone) => timezoneIdentifierKey(timezone.timeZoneID))
          .toList();

      expect(keys, everyElement(matches(_kebabCase)));
      expect(keys.toSet(), hasLength(keys.length));
    });
  });

  // E2E tests locate the page's controls by these (constitution 11.2, 11.3): a
  // timezone by the router's ID for it, never by its translated name.
  group('identifiers', () {
    late MockTimezoneNotifier notifier;

    mockDependencyRegister();

    setUp(() {
      notifier = MockTimezoneNotifier();
      when(notifier.build())
          .thenReturn(TimezoneState.fromMap(timezoneTestState));
      when(notifier.fetch()).thenAnswer((_) async {});
      when(notifier.isSupportDaylightSaving()).thenReturn(true);
      when(notifier.isSelectedTimezone(any)).thenReturn(false);
    });

    testWidgets('the daylight saving switch, and a timezone by its ID',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.setScreenSize(device1440w);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        config: LinksysRouteConfig(noNaviRail: true),
        overrides: [timezoneProvider.overrideWith(() => notifier)],
        child: const TimezoneView(),
      ));
      await tester.pumpAndSettle();

      // The first and the third timezone of the fixture.
      final problems = {
        for (final id in [
          'admin-timezone-dst',
          'admin-timezone-item-gmt0-no-dst',
          'admin-timezone-item-est5-no-dst',
        ])
          id: identifierProblem(tester, id),
      };
      await tester
          .tap(find.bySemanticsIdentifier('admin-timezone-item-est5-no-dst'));
      await tester.tap(find.bySemanticsIdentifier('admin-timezone-dst'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(problems.values, everyElement(isNull), reason: '$problems');
      verify(notifier.setSelectedTimezone(2)).called(1);
      verify(notifier.setDaylightSaving(true)).called(1);
    });
  });
}
