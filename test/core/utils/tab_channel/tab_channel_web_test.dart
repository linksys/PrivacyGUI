// The web implementation in a real browser (`flutter test --platform chrome`);
// the Dart VM skips this file. One page cannot stand for two tabs, so what is
// checked here is what one tab must get right on its own (#2072).
@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/utils/tab_channel/tab_channel.dart';

void main() {
  test('a tab does not answer itself', () async {
    // The answer of a page that is still this tab's would make a reload of it
    // — its own page gone, a new one asking — read as a second tab.
    final stop = answerOtherTabs('privacy_gui.test', '900');
    addTearDown(stop);

    expect(
        await askOtherTabs('privacy_gui.test', '900',
            wait: const Duration(milliseconds: 200)),
        isFalse);
  });

  test('nobody answers a key nobody holds', () async {
    expect(
        await askOtherTabs('privacy_gui.test', '901',
            wait: const Duration(milliseconds: 100)),
        isFalse);
  });

  test('answering can be stopped, twice, without throwing', () {
    final stop = answerOtherTabs('privacy_gui.test', '902');
    stop();
    stop();
  });
}
