import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/components/localizations/service_error_localizations.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';

import '../mocks/test_data/usp_envelope_test_data.dart';

/// What a failed write leaves the user and the log with: the message the page
/// shows for it (English) and the error as the log prints it (`'$error'`).
///
/// Built for #2169's characterization: these tests never name the error type
/// a service throws, only what it does to the screen and the log, so the
/// same file can run before and after that type is replaced.
typedef RefusalSeen = ({String message, String logged});

/// Runs [write], which must fail, and returns what it threw.
///
/// The write runs in [WidgetTester.runAsync], so a service that waits on a
/// real timer still finishes, and the event queue is drained after it, so
/// what the failure set off without awaiting it has run too.
Future<Object> errorOf(
    WidgetTester tester, Future<Object?> Function() write) async {
  Object? error;
  await tester.runAsync(() async {
    try {
      await write();
    } catch (e) {
      error = e;
    }
    // What the failure set off without awaiting it (a re-read of a cache it
    // invalidated) runs before the caller looks.
    await pumpEventQueue();
  });
  expect(error, isNotNull, reason: 'the write was expected to fail');
  return error!;
}

/// A [BuildContext] under the app's localizations, in English.
Future<BuildContext> englishContext(WidgetTester tester) async {
  late BuildContext context;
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
      context = c;
      return const SizedBox();
    }),
  ));
  return context;
}

/// Runs [write], which must fail, and reads what [RefusalSeen] holds from
/// the error it threw (see [errorOf]).
Future<RefusalSeen> refusalOf(
    WidgetTester tester, Future<Object?> Function() write) async {
  final error = await errorOf(tester, write);
  final context = await englishContext(tester);
  return (message: localizeServiceError(context, error), logged: '$error');
}

/// A Set the router refused as a whole: [path] was refused with [code] and
/// [message], and nothing was written.
Map<String, dynamic> setRefused(String path,
        {int code = 7012, String message = 'Request denied'}) =>
    UspEnvelopeTestData.parameterErrors(
      {path: (code: code, message: message)},
      success: false,
    );

/// A Set the router took in part: [path] was refused with [code] and
/// [message], and [written] was written.
Map<String, dynamic> setPartlyRefused(String path,
        {required Map<String, dynamic> written,
        int code = 7012,
        String message = 'Request denied'}) =>
    UspEnvelopeTestData.parameterErrors(
      {path: (code: code, message: message)},
      success: true,
      data: written,
    );

/// Answers every Set on [usp], with or without `allowPartial`, with [answer].
void answerSets(UspClient usp, Map<String, dynamic> answer) {
  when(() => usp.set(any())).thenAnswer((_) async => answer);
  when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
      .thenAnswer((_) async => answer);
}

/// The capture pass: prints what [seen] holds (and [reads], the router reads
/// a refused save made after it), for the expected values a test then
/// asserts. A test that still calls this asserts nothing; none is committed
/// that way.
void pin(String key, RefusalSeen seen, {int? reads}) {
  // ignore: avoid_print
  print('PIN>>${jsonEncode({
        'key': key,
        'message': seen.message,
        'logged': seen.logged,
        'reads': reads,
      })}<<PIN');
}
