import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/components/layout_blocks.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/topology/providers/node_detail_provider.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../layout_gate/surface.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../util/settle.dart';

/// Node detail's backhaul band and medium (#2019, PRODUCT_MANAGEMENT#124
/// REQ-12).
///
/// A wireless backhaul shows the band of the parent radio it is on, and
/// `unknown` when firmware gives none (REQ-8). A wired one shows no band. The
/// interface tile names the medium in the viewer's language, not as
/// firmware's `LinkType` string.
void main() {
  UspNodeDetailState slaveWith(BackhaulInfo backhaul) => UspNodeDetailState(
        node: SlaveNode(
          deviceId: 'AA:BB:CC:DD:EE:0A',
          dataElementsId: 'AA:BB:CC:DD:EE:0A',
          model: 'M60',
          backhaul: backhaul,
        ),
      );

  Future<void> pumpNodeDetail(
      WidgetTester tester, UspNodeDetailState state) async {
    await setLayoutSurface(tester, const Size(1280, 1800));
    await tester.pumpWidget(pageSurfaceHost(
      view: UspNodeDetailView(deviceId: state.node!.deviceId),
      locale: const Locale('en'),
      overrides: nodeDetailOverrides(state),
    ));
    // The node card's `AppImage.provider` never completes under the test
    // binding, so `pumpAndSettle` would time out on it.
    await settleIgnoringAnimations(tester);
  }

  Finder bandTile() => find.ancestor(
        of: find.text('Band'),
        matching: find.byType(LayoutBlock),
      );

  Finder interfaceTile() => find.ancestor(
        of: find.text('Interface'),
        matching: find.byType(LayoutBlock),
      );

  testWidgets('a wireless backhaul shows the band of its parent radio',
      (tester) async {
    await pumpNodeDetail(
        tester,
        slaveWith(const BackhaulInfo(
            linkType: 'Wi-Fi', signalStrength: -52, band: '5GHz')));

    expect(bandTile(), findsOneWidget);
    expect(find.descendant(of: bandTile(), matching: find.text('5GHz')),
        findsOneWidget);
  });

  testWidgets('a wireless backhaul with no band from firmware says Unknown',
      (tester) async {
    await pumpNodeDetail(
        tester, slaveWith(const BackhaulInfo(linkType: 'Wi-Fi')));

    expect(bandTile(), findsOneWidget,
        reason: 'a wireless link is on some band; the tile says it is not '
            'known rather than disappearing');
    expect(find.descendant(of: bandTile(), matching: find.text('Unknown')),
        findsOneWidget);
  });

  testWidgets('a wired backhaul has no band tile', (tester) async {
    // A band on the model would be a builder defect, but the page must not
    // show one beside a wire whatever the model says.
    await pumpNodeDetail(tester,
        slaveWith(const BackhaulInfo(linkType: 'Ethernet', band: '5GHz')));

    expect(interfaceTile(), findsOneWidget);
    expect(bandTile(), findsNothing);
  });

  // `WiFi` and `Ethernet` are the en strings, which differ from firmware's
  // `Wi-Fi` and the `ETHERNET` spelling below: the tile reads the locale, not
  // the firmware string. One test each: a test pumps one page.
  testWidgets('a wireless interface is named in the viewer\'s language',
      (tester) async {
    await pumpNodeDetail(
        tester, slaveWith(const BackhaulInfo(linkType: 'Wi-Fi')));
    expect(find.descendant(of: interfaceTile(), matching: find.text('WiFi')),
        findsOneWidget);
    expect(find.text('Wi-Fi'), findsNothing);
  });

  testWidgets('a wired interface is named in the viewer\'s language',
      (tester) async {
    await pumpNodeDetail(
        tester, slaveWith(const BackhaulInfo(linkType: 'ETHERNET')));
    expect(
        find.descendant(of: interfaceTile(), matching: find.text('Ethernet')),
        findsOneWidget);
    expect(find.text('ETHERNET'), findsNothing);
  });
}
