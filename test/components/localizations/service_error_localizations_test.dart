import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/components/localizations/service_error_localizations.dart';
import 'package:privacy_gui/core/errors/refusal_reason.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_refusal_reason.dart';
import 'package:privacy_gui/core/usp/models/usp_operation_result.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/localization/localization_hook.dart';

/// These tests assert the TYPE/CODE → l10n-key mapping rather than the literal
/// English text, so they stay green when copy changes but break the moment the
/// mapping drifts. The expected value is `loc(ctx).errorXxx`, captured from the
/// same context, never a hardcoded string.

UspErrorDetail _detail(int code) => UspErrorDetail(
    requestedPath: 'Device.X.1.', errorCode: code, errorMessage: 'raw');

UspCompleteFailureError _completeWith(int code) =>
    UspCompleteFailureError(summary: 's', failures: [_detail(code)]);

void main() {
  // Pumps a minimal localized widget tree and hands the BuildContext back so
  // tests can call both localizeServiceError(ctx, ...) and loc(ctx).
  Future<BuildContext> pumpContext(WidgetTester tester) async {
    late BuildContext captured;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Builder(builder: (c) {
        captured = c;
        return const SizedBox();
      }),
    ));
    return captured;
  }

  group('localizeServiceError — type → key', () {
    testWidgets('maps each sealed subtype to its l10n string', (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);

      final cases = <ServiceError, String>{
        const NotAuthenticatedError(): l.errorNotAuthenticated,
        const InvalidCredentialsError(): l.errorInvalidCredentials,
        const SessionTokenExpiredError(): l.errorSessionExpired,
        const InvalidSessionTokenError(): l.errorInvalidSessionToken,
        const UnauthorizedError(): l.errorUnauthorized,
        const ResourceNotFoundError(): l.errorResourceNotFound,
        const DeviceNotOnNetworkError(): l.errorDeviceNotOnNetwork,
        const InvalidInputError(): l.errorInvalidInput,
        const NetworkError(): l.errorNetwork,
        const ConnectivityError(): l.errorConnectivity,
        const TimeoutError(): l.errorTimeout,
        const SavedButUnconfirmedError(NetworkError()):
            l.errorSavedButUnconfirmed,
        const SaveDiscardedForRouterRowsError():
            l.errorSaveDiscardedForRouterRows,
        const ServiceNotInitializedError(): l.errorServiceNotReady,
        // Infrastructure-level types fall back to the generic message.
        const StorageError(): l.errorUnexpected,
        const SerialNumberMismatchError(expected: 'a', actual: 'b'):
            l.errorUnexpected,
        // The user's own cancel: callers return before localizing it.
        const OperationCancelledError(): l.errorUnexpected,
      };

      cases.forEach((error, expected) {
        expect(localizeServiceError(ctx, error), expected,
            reason: '${error.runtimeType} should map to its l10n key');
      });
    });

    testWidgets('UnexpectedError surfaces detail when present, else fallback',
        (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);

      expect(localizeServiceError(ctx, const UnexpectedError(detail: 'boom')),
          'boom');
      expect(localizeServiceError(ctx, const UnexpectedError()),
          l.errorUnexpected);
    });

    testWidgets('non-ServiceError falls back to errorUnexpected',
        (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);

      expect(localizeServiceError(ctx, Exception('not a service error')),
          l.errorUnexpected);
      expect(localizeServiceError(ctx, 'plain string'), l.errorUnexpected);
    });
  });

  group('batch (_localizeBatch / _localizeFaultCode) — first failure code', () {
    testWidgets('invalid-input codes → errorInvalidInput', (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);
      for (final code in [7004, 7005, 7006, 9008]) {
        expect(
            localizeServiceError(ctx, _completeWith(code)), l.errorInvalidInput,
            reason: 'code $code should map to errorInvalidInput');
      }
    });

    testWidgets('not-found codes → errorResourceNotFound', (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);
      for (final code in [7016, 7026, 7027, 9005, 9007]) {
        expect(localizeServiceError(ctx, _completeWith(code)),
            l.errorResourceNotFound,
            reason: 'code $code should map to errorResourceNotFound');
      }
    });

    // #1533. This is the assertion the fix exists for, and the one that was
    // missing when the mapper first shipped: mapping a refusal to
    // `UspCompleteFailureError` is not enough, because `_localizeBatch` answers
    // `errorUnexpected` — "Something went wrong" — for an *empty* failures list.
    // A refusal must name itself, and the negative half is what pins that.
    testWidgets('7022 → errorCommandRefused, and never the generic fallback',
        (tester) async {
      final ctx = await pumpContext(tester);
      expect(localizeServiceError(ctx, _completeWith(7022)),
          loc(ctx).errorCommandRefused);
      expect(localizeServiceError(ctx, _completeWith(7022)),
          isNot(loc(ctx).errorUnexpected));
      expect(localizeServiceError(ctx, _completeWith(7022)),
          isNot(loc(ctx).errorNetwork));
    });

    testWidgets('9001 → errorUnauthorized', (tester) async {
      final ctx = await pumpContext(tester);
      expect(localizeServiceError(ctx, _completeWith(9001)),
          loc(ctx).errorUnauthorized);
    });

    testWidgets('9999 (client transport, never reached router) → errorNetwork',
        (tester) async {
      final ctx = await pumpContext(tester);
      expect(localizeServiceError(ctx, _completeWith(9999)),
          loc(ctx).errorNetwork);
    });

    testWidgets(
        '9997 (input the client refused) → errorInvalidInput, as a thrown '
        'Validation error maps', (tester) async {
      final ctx = await pumpContext(tester);
      expect(localizeServiceError(ctx, _completeWith(9997)),
          loc(ctx).errorInvalidInput);
    });

    testWidgets(
        '9998 (an answer the client could not decode) → errorUnexpected, not '
        'errorNetwork', (tester) async {
      final ctx = await pumpContext(tester);
      expect(localizeServiceError(ctx, _completeWith(9998)),
          loc(ctx).errorUnexpected);
    });

    testWidgets('unknown vendor code → errorUnexpected (no raw text leak)',
        (tester) async {
      final ctx = await pumpContext(tester);
      expect(localizeServiceError(ctx, _completeWith(7099)),
          loc(ctx).errorUnexpected);
    });

    testWidgets('empty failures list → errorUnexpected', (tester) async {
      final ctx = await pumpContext(tester);
      expect(
          localizeServiceError(
              ctx, const UspCompleteFailureError(summary: 's', failures: [])),
          loc(ctx).errorUnexpected);
    });

    testWidgets('uses the FIRST failure when several are present',
        (tester) async {
      final ctx = await pumpContext(tester);
      final error = UspCompleteFailureError(
        summary: 's',
        failures: [_detail(9001), _detail(7006)],
      );
      // 9001 is first → unauthorized, not invalidInput.
      expect(localizeServiceError(ctx, error), loc(ctx).errorUnauthorized);
    });

    testWidgets('UspPartialFailureError also localizes via first failure',
        (tester) async {
      final ctx = await pumpContext(tester);
      final error = UspPartialFailureError(
        summary: 's',
        successPaths: const ['Device.Y.1.'],
        failures: [_detail(7026)],
      );
      expect(localizeServiceError(ctx, error), loc(ctx).errorResourceNotFound);
    });
  });

  // linksys/FWDEV#204 (#1775): a refused write names its reason on the refused
  // leaf, and the USP layer reads it into `refusalReason`. The localizer
  // chooses from that field and never from the router's text.
  group('batch — the reason the router named', () {
    UspErrorDetail refused(UspRefusalReason reason, {String message = 'raw'}) =>
        UspErrorDetail(
          requestedPath: 'Device.NAT.PortMapping.2.ExternalPort',
          errorCode: 7012,
          errorMessage: message,
          refusalReason: reason,
        );
    // What every other leaf of a refused Set carries (bench 2026-10-12).
    const groupFailed = UspErrorDetail(
      requestedPath: 'Device.NAT.PortMapping.2.Description',
      errorCode: 7012,
      errorMessage: "SetParameterGroup: group set failed at "
          "'Device.NAT.PortMapping.2.ExternalPort' (Invalid value)",
    );

    testWidgets('each reason has its own message', (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);
      final expected = <UspRefusalReason, String>{
        UspRefusalReason.rulesOverlap: l.errorRefusedRulesOverlap,
        UspRefusalReason.tooManyRules: l.errorRefusedTooManyRules,
        UspRefusalReason.invalidInternalServerIpAddress:
            l.errorRefusedInvalidInternalServerIpAddress,
        UspRefusalReason.descriptionTooLong: l.errorRefusedDescriptionTooLong,
        UspRefusalReason.invalidDestinationIpAddress:
            l.errorRefusedInvalidDestinationIpAddress,
        UspRefusalReason.invalidDestinationMacAddress:
            l.errorRefusedInvalidDestinationMacAddress,
        UspRefusalReason.multipleDestinations:
            l.errorRefusedMultipleDestinations,
        UspRefusalReason.invalidSourceRestriction:
            l.errorRefusedInvalidSourceRestriction,
        UspRefusalReason.noPortRanges: l.errorRefusedNoPortRanges,
        UspRefusalReason.invalidPortRange: l.errorRefusedInvalidPortRange,
        UspRefusalReason.invalidPort: l.errorRefusedInvalidPort,
        UspRefusalReason.descriptionInUse: l.errorRefusedDescriptionInUse,
      };
      expect(expected.keys.toSet(),
          UspRefusalReason.values.toSet()..remove(UspRefusalReason.unknown));
      expect(expected.values.toSet(), hasLength(expected.length),
          reason: 'no two reasons share a message');
      expected.forEach((reason, message) {
        expect(
            localizeServiceError(
                ctx,
                UspCompleteFailureError(
                    summary: 's', failures: [refused(reason)])),
            message,
            reason: '$reason');
      });
    });

    testWidgets(
        'the refused leaf decides, wherever it is listed, for a complete or a '
        'partial failure', (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);
      final failures = [
        groupFailed,
        refused(UspRefusalReason.rulesOverlap),
        groupFailed,
      ];
      expect(
          localizeServiceError(
              ctx, UspCompleteFailureError(summary: 's', failures: failures)),
          l.errorRefusedRulesOverlap);
      expect(
          localizeServiceError(
              ctx,
              UspPartialFailureError(
                  summary: 's', successPaths: const [], failures: failures)),
          l.errorRefusedRulesOverlap);
    });

    testWidgets(
        'the message is chosen from the reason, never from errorMessage',
        (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);
      // The router's text names one reason, the field another: the field wins.
      expect(
          localizeServiceError(
              ctx,
              UspCompleteFailureError(summary: 's', failures: [
                refused(UspRefusalReason.tooManyRules,
                    message: 'ErrorRulesOverlap: external port 18080 is '
                        'already forwarded.'),
              ])),
          l.errorRefusedTooManyRules);
      // A name in the text with no reason read from it is not a reason: the
      // fault code decides, as before (7012 has no message of its own).
      expect(
          localizeServiceError(
              ctx,
              UspCompleteFailureError(summary: 's', failures: [
                refused(UspRefusalReason.unknown,
                    message: 'ErrorRulesOverlap: external port 18080 is '
                        'already forwarded.'),
              ])),
          l.errorUnexpected);
    });

    testWidgets(
        'a request refused as a whole that names a reason reads as the '
        'refusal, not by its code', (tester) async {
      // usp-client 0.15.0 keeps the router's code for a request it refuses as
      // a whole (7005 for an atomic Set across USP Services); up to 0.14.0 it
      // was 9999, which alone would read as a network error (#1787).
      final ctx = await pumpContext(tester);
      final l = loc(ctx);
      expect(
          localizeServiceError(
              ctx,
              const UspCompleteFailureError(summary: 's', failures: [
                UspErrorDetail(
                  requestedPath: 'Device.Firewall.DMZ.1.DestIP',
                  errorCode: 7005,
                  errorMessage: 'raw',
                  refusalReason: UspRefusalReason.multipleDestinations,
                ),
              ])),
          l.errorRefusedMultipleDestinations);
    });
  });

  // ---------------------------------------------------------------------------
  // Characterization: the error object AS THE PROVIDER LAYER HANDS IT OVER.
  //
  // Every test above constructs the ServiceError inline, so they verify the
  // mapper in isolation. They cannot see a change in what riverpod delivers.
  // That matters because `localizeServiceError` opens with
  //
  //   if (error is! ServiceError) return l.errorUnexpected;
  //   (lib/components/localizations/service_error_localizations.dart:29)
  //
  // so anything that wraps the error on its way out of a provider silently
  // collapses all 13 specific messages to the generic one. Nothing would fail:
  // the mapper still works, the UI still shows a dialog, and the dialog just
  // stops telling the user what went wrong. Surface at risk: 23 `requireValue`
  // sites, 59 `is XxxError` checks, 104 files referencing ServiceError.
  //
  // The tests below pin the passthrough on the four routes an error actually
  // takes out of a provider, so a wrapping layer shows up as a red test rather
  // than as degraded copy. See #1501.
  // ---------------------------------------------------------------------------
  group('ServiceError identity through a provider read', () {
    /// Async provider whose build fails with a concrete ServiceError subtype.
    ///
    /// Declared once and shared by the four tests below. That is safe because a
    /// provider object is only a descriptor — the state lives in the
    /// `ProviderContainer`, and each test builds its own, so nothing crosses
    /// between them.
    final failingAsync = FutureProvider<int>(
      (ref) async => throw const InvalidCredentialsError(),
    );

    /// Sync provider that throws — a different riverpod code path from the
    /// async one, and the one behind `ref.read` in build methods.
    final failingSync = Provider<int>(
      (ref) => throw const TimeoutError(),
    );

    testWidgets('AsyncError.error is the raw subtype → specific message',
        (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.listen(failingAsync, (_, __) {});
      try {
        await container.read(failingAsync.future);
      } catch (_) {
        // The state, not the throw, is what this test reads.
      }

      final error = container.read(failingAsync).error!;
      expect(error, isA<InvalidCredentialsError>(),
          reason: 'a wrapper here would defeat the `is! ServiceError` guard');
      expect(localizeServiceError(ctx, error), l.errorInvalidCredentials);
      expect(localizeServiceError(ctx, error), isNot(l.errorUnexpected),
          reason: 'spelled out because errorUnexpected is exactly how a '
              'wrapping layer would fail — quietly, with no exception');
    });

    testWidgets('awaiting `.future` throws the raw subtype → specific message',
        (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      Object? caught;
      try {
        await container.read(failingAsync.future);
      } catch (e) {
        caught = e;
      }

      expect(caught, isA<InvalidCredentialsError>());
      expect(localizeServiceError(ctx, caught!), l.errorInvalidCredentials);
    });

    testWidgets('`requireValue` throws the raw subtype → specific message',
        (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.listen(failingAsync, (_, __) {});
      try {
        await container.read(failingAsync.future);
      } catch (_) {}

      Object? caught;
      try {
        container.read(failingAsync).requireValue;
      } catch (e) {
        caught = e;
      }

      expect(caught, isA<InvalidCredentialsError>());
      expect(localizeServiceError(ctx, caught!), l.errorInvalidCredentials);
    });

    testWidgets('a sync provider throw also arrives unwrapped', (tester) async {
      final ctx = await pumpContext(tester);
      final l = loc(ctx);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      Object? caught;
      try {
        container.read(failingSync);
      } catch (e) {
        caught = e;
      }

      expect(caught, isA<TimeoutError>());
      expect(localizeServiceError(ctx, caught!), l.errorTimeout);
    });
  });

  // #2169: the neutral write refusals and node failures read exactly as the
  // USP batch failures they replace. The USP types are the oracle while both
  // exist; their answers become literals when the USP types are removed.
  group('write refusals read as the batch failures they replace', () {
    UspCompleteFailureError old(int code, UspRefusalReason reason) =>
        UspCompleteFailureError(summary: 's', failures: [
          UspErrorDetail(
              requestedPath: 'Device.X.1.',
              errorCode: code,
              errorMessage: 'raw',
              refusalReason: reason),
        ]);

    testWidgets('every reason, refused as a whole and in part', (tester) async {
      final ctx = await pumpContext(tester);
      for (final reason in RefusalReason.values) {
        final refusal = WriteRefusal(code: 7012, reason: reason);
        final expected = localizeServiceError(
            ctx, old(7012, UspRefusalReason.values.byName(reason.name)));
        expect(
            localizeServiceError(
                ctx, WriteRefusedError(summary: 's', refusals: [refusal])),
            expected,
            reason: reason.name);
        expect(
            localizeServiceError(ctx,
                WritePartlyRefusedError(summary: 's', refusals: [refusal])),
            expected,
            reason: reason.name);
      }
    });

    testWidgets('a refusal that names no reason reads by its code',
        (tester) async {
      final ctx = await pumpContext(tester);
      for (final code in [7004, 7016, 7022, 9001, 9007, 9998, 9999, 7012]) {
        expect(
            localizeServiceError(
                ctx,
                WriteRefusedError(
                    summary: 's', refusals: [WriteRefusal(code: code)])),
            localizeServiceError(ctx, old(code, UspRefusalReason.unknown)),
            reason: '$code');
      }
    });

    testWidgets('a named reason anywhere wins over the first code',
        (tester) async {
      final ctx = await pumpContext(tester);
      expect(
          localizeServiceError(
              ctx,
              const WriteRefusedError(summary: 's', refusals: [
                WriteRefusal(code: 7004),
                WriteRefusal(code: 7012, reason: RefusalReason.rulesOverlap),
              ])),
          loc(ctx).errorRefusedRulesOverlap);
    });

    testWidgets('no refusals at all reads as unexpected', (tester) async {
      final ctx = await pumpContext(tester);
      expect(
          localizeServiceError(
              ctx, const WriteRefusedError(summary: 's', refusals: [])),
          loc(ctx).errorUnexpected);
    });

    testWidgets(
        'node failures read as their codes did, the command not sent as '
        'refused', (tester) async {
      final ctx = await pumpContext(tester);
      expect(localizeServiceError(ctx, const NodeUnreachableError()),
          localizeServiceError(ctx, old(9007, UspRefusalReason.unknown)));
      expect(localizeServiceError(ctx, const NodeActionNotConfirmedError()),
          localizeServiceError(ctx, old(7022, UspRefusalReason.unknown)));
      expect(localizeServiceError(ctx, const NodeActionRefusedError()),
          loc(ctx).errorCommandRefused);
    });

    test('they log what the service wrote, a part written with "(Partial)"',
        () {
      expect(
          '${const WriteRefusedError(summary: 'DMZ update failed: x', refusals: [])}',
          'DMZ update failed: x');
      expect(
          '${const WritePartlyRefusedError(summary: 'DMZ update failed: x', refusals: [])}',
          '(Partial) DMZ update failed: x');
      expect('${const NodeUnreachableError(detail: 'Blink start failed: x')}',
          'Blink start failed: x');
      expect('${const NodeActionNotConfirmedError(detail: 'refused (7022)')}',
          'refused (7022)');
      expect('${const NodeActionRefusedError(detail: 'refused (7003)')}',
          'refused (7003)');
    });
  });
}
