// The top bar's debug gesture and the app's shortcut export the log, then
// show the exported file's name (exportLogAndShowSnackBar). Off the web, the
// log is read from Storage and handed to share_plus's share sheet.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/core/utils/storage.dart';
import 'package:privacy_gui/page/components/shortcuts/snack_bar.dart';

void main() {
  late Directory temp;

  /// The file names the share sheet was handed.
  late List<String> shared;

  setUpAll(() {
    // The app's logger keeps the log file Storage names when it is first
    // used. Using it now, before Storage.init(), keeps the app's own lines
    // out of the test's log file.
    logger.d('snack_bar_test');
  });

  setUp(() {
    temp = Directory.systemTemp.createTempSync('snack_bar_');
    shared = [];
    PackageInfo.setMockInitialValues(
      appName: 'Linksys',
      packageName: 'com.linksys.privacygui',
      version: '1.3.7',
      buildNumber: '581',
      buildSignature: '',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => temp.path);
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/share'), (call) async {
      final args = call.arguments as Map<Object?, Object?>;
      shared.addAll([
        for (final path in args['paths'] as List)
          (path as String).split('/').last,
      ]);
      return 'com.apple.UIKit.activity.Mail';
    });
  });

  tearDown(() => temp.deleteSync(recursive: true));

  testWidgets('exporting the log shows the name of the file it exported',
      (tester) async {
    await tester.runAsync(() async => await Storage.init());
    File('${temp.path}/logger.txt').writeAsStringSync('[Auth]: logout\n');
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      })),
    ));

    await tester.runAsync(() => exportLogAndShowSnackBar(context));
    await tester.pump();

    final shown = tester
        .widget<Text>(find.textContaining('Log exported - '))
        .data!
        .substring('Log exported - '.length);
    expect(
        shown, matches(RegExp(r'^log-\d{4}-\d\d-\d\d_\d\d_\d\d_\d\d\.txt$')));
    // The file the share sheet got. Off the web, exportFile adds `.txt` to
    // the name it is given, which already ends in `.txt`.
    expect(shared.single, startsWith(shown));
  });
}
