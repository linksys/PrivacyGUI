import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/components/wifi_ui.dart';

/// [meshBackhaulMediumLabel], the one rule by which node detail, the
/// topology's tree row and popup, and the diagnostics tiles name a backhaul
/// medium (#2019).
///
/// `de` is the locale that tells the rule apart from printing firmware's
/// string: its word for Wi-Fi is `WLAN`.
void main() {
  Future<String? Function(String?)> labelsIn(
      WidgetTester tester, Locale locale) async {
    late BuildContext captured;
    await tester.pumpWidget(MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) {
        captured = context;
        return const SizedBox();
      }),
    ));
    return (linkType) => meshBackhaulMediumLabel(captured, linkType);
  }

  testWidgets('a named medium is the locale\'s word, not firmware\'s',
      (tester) async {
    final label = await labelsIn(tester, const Locale('de'));
    final de = lookupAppLocalizations(const Locale('de'));

    expect(label('Wi-Fi'), de.wifi);
    expect(de.wifi, isNot('Wi-Fi'),
        reason: 'the check only means something where the two differ');
    expect(label('Ethernet'), de.ethernet);
    expect(label(' ETHERNET '), de.ethernet,
        reason: 'wired is recognised whatever its case and padding');
  });

  testWidgets('no named medium is null, for the caller to fill',
      (tester) async {
    final label = await labelsIn(tester, const Locale('en'));

    expect(label(null), isNull);
    expect(label(''), isNull);
    expect(label('None'), isNull,
        reason: '`None` says there is no backhaul, not that it is Wi-Fi');
  });
}
