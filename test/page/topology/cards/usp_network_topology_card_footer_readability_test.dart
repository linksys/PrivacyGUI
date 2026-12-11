@Tags(['layout-gate'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/dashboard/models/display_mode.dart';
import 'package:privacy_gui/page/dashboard/models/usp_widget_specs.dart';

import '../../../layout_gate/locale_tag.dart';
import '../../../util/app_test_fonts.dart';
import '../../../util/dashboard/card_data_profiles.dart';
import '../../../util/dashboard/dashboard_card_probe.dart';
import '../../../util/dashboard/text_readability_probe.dart';

/// The Topology card's footer reads whole in every locale when it carries the
/// router-only invitation (#2017, REQ-16): "Add nodes" and "View details" both.
///
/// The gate only asks whether a `RenderFlex` overflowed, and an ellipsis is not
/// an overflow, so the first version of this footer passed it while showing
/// "⊕ Add …" at every usual card width, English included: each end of the row
/// was capped at half of it. The card profile's `'Add nodes'` marker passed too,
/// because `find.text` matches the widget's data, not what is painted.
///
/// From the card's narrowest width, 261px, where the two stack: neither label
/// can be wider than the row alone, so a width that reads at the floor reads
/// at every width above it.
void main() {
  setUpAll(() async => loadAppFonts());

  final spec = UspWidgetSpecs.all.firstWhere((s) => s.id == 'topology');
  final constraints = spec.getConstraints(DisplayMode.normal);

  for (final width in const [261.0, 288.0, 320.0, 400.0]) {
    testWidgets(
        'at ${width.toStringAsFixed(0)}px, the invitation and View details '
        'read whole in every locale', (tester) async {
      final handle = tester.ensureSemantics();
      final damage = <String>[];
      for (final locale in AppLocalizations.supportedLocales) {
        final tag = localeTag(locale);
        await probeCardOverflow(
          tester,
          cardId: spec.id,
          widthCase: CardWidthCase(
            screenWidth: 1440,
            cardWidth: width,
            columnSpan: constraints.preferredColumns,
            label: 'footer',
          ),
          cardHeightRows: constraints.minHeightRows,
          tabIndex: 0,
          locale: locale,
          extraOverrides: topologyRouterOnlyProfile.overrides(),
        );

        final invitation =
            find.bySemanticsIdentifier('topology-card-add-nodes');
        expect(invitation, findsOneWidget,
            reason: '$tag: the premise is a router-only network');
        // The button's last paragraph is its label; the first is its icon.
        final label = find
            .descendant(of: invitation, matching: find.byType(RichText))
            .last;
        final viewDetails =
            find.text(lookupAppLocalizations(locale).viewDetails);
        for (final (name, text) in [
          ('Add nodes', label),
          ('View details', viewDetails),
        ]) {
          if (tester.isTextClipped(text)) {
            final p = tester.paragraphOf(text);
            damage.add('$tag: $name "${p.text.toPlainText()}" cut — granted '
                '${p.size.width.toStringAsFixed(1)}px, needs '
                '${p.getMaxIntrinsicWidth(double.infinity).toStringAsFixed(1)}px');
          }
        }
      }
      expect(damage, isEmpty, reason: damage.join('\n'));
      handle.dispose();
    });
  }
}
