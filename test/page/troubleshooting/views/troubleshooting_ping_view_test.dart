// Troubleshooting's Ping page, which follows the router's ping status, and the
// identifiers E2E tests locate its controls by (constitution 11.2, 11.3).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/models/ping_status.dart';
import 'package:privacy_gui/core/jnap/result/jnap_result.dart';
import 'package:privacy_gui/page/troubleshooting/_troubleshooting.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';

/// A router whose ping status cannot be read once, part way through.
class _PingWithOneFailedRead extends TroubleshootingNotifier {
  @override
  Future ping({required String host, required int? pingCount}) async {}

  @override
  Stream<PingStatus> getPingStatus() async* {
    yield const PingStatus(isRunning: true, pingLog: 'PING linksys.com');
    yield* Stream.error(const JNAPError(result: 'ErrorUnknown'));
    yield const PingStatus(
        isRunning: false, pingLog: 'PING linksys.com\n64 bytes\ndone');
  }
}

/// A router that records the pings it is asked for.
class _RecordedPing extends TroubleshootingNotifier {
  final pings = <(String, int?)>[];

  @override
  Future ping({required String host, required int? pingCount}) async =>
      pings.add((host, pingCount));

  @override
  Stream<PingStatus> getPingStatus() =>
      Stream.value(const PingStatus(isRunning: false, pingLog: 'done'));
}

const _countIds = [
  'troubleshooting-ping-count-item-5',
  'troubleshooting-ping-count-item-10',
  'troubleshooting-ping-count-item-15',
  'troubleshooting-ping-count-item-unlimited',
];

void main() {
  mockDependencyRegister();

  testWidgets('keeps showing the ping past a status it cannot read',
      (tester) async {
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(overrides: [
      troubleshootingProvider.overrideWith(() => _PingWithOneFailedRead()),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(testableSingleRoute(
      provider: container,
      locale: const Locale('en'),
      child: const TroubleshootingPingView(),
    ));
    await tester.pumpAndSettle();

    // The host field; the count dropdown has a text field of its own.
    await tester.enterText(find.byType(TextField).first, 'linksys.com');
    await tester.tap(find.text('Ping'));
    await tester.pumpAndSettle();

    expect(find.textContaining('done'), findsOneWidget);
  });

  testWidgets('a test pings a host a number of times by identifiers',
      (tester) async {
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = _RecordedPing();
    final container = ProviderContainer(
        overrides: [troubleshootingProvider.overrideWith(() => router)]);
    addTearDown(container.dispose);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(testableSingleRoute(
      provider: container,
      locale: const Locale('en'),
      child: const TroubleshootingPingView(),
    ));
    await tester.pumpAndSettle();

    final found = identifierCounts([
      'troubleshooting-ping-host',
      'troubleshooting-ping-count',
      'troubleshooting-ping-start',
    ]);
    await tester.enterText(
        find.bySemanticsIdentifier('troubleshooting-ping-host'), 'linksys.com');
    await tester.tap(find.bySemanticsIdentifier('troubleshooting-ping-count'));
    await tester.pumpAndSettle();
    final counts = identifierCounts(_countIds);
    await tester
        .tap(find.bySemanticsIdentifier('troubleshooting-ping-count-item-10'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('troubleshooting-ping-start'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    expect(counts.values, everyElement(1), reason: '$counts');
    expect(router.pings, [('linksys.com', 10)]);
  });
}
