// Off the web (the Dart VM, tests, mobile) the conditional export selects the
// stub: there are no other tabs, so nobody answers and nothing is answered.
// The web implementation needs a browser; it is checked there (#2072).

import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/utils/tab_channel/tab_channel.dart';

void main() {
  test('off the web, no other tab answers', () async {
    expect(await askOtherTabs('channel', 'key'), isFalse);
  });

  test('off the web, answering is a no-op that can be stopped twice', () {
    final stop = answerOtherTabs('channel', 'key');
    stop();
    stop();
    expect(askOtherTabs('channel', 'key'), completion(isFalse));
  });
}
