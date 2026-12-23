import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/ethernet_port_ui_model.dart';
import 'package:privacy_gui/page/dashboard/views/dialogs/ethernet_port_detail_dialog.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// On a router with one interface per LAN port (#2110) a port's link state is
/// the router's own, but which hosts are on it is known only when Hosts names
/// the port in `Layer1Interface`. A port that is up with no host placed on it
/// therefore has devices nobody can name, not none.
final _testTheme = AppTheme.create(
  brightness: Brightness.light,
  seedColor: Colors.blue,
  designThemeBuilder: (c) => CustomDesignTheme.fromJson({'style': 'flat'}),
);

EthernetPortUIModel _lanPort({required bool isUp}) => EthernetPortUIModel(
      name: 'lan3',
      label: 'LAN 3',
      isWan: false,
      isUp: isUp,
      rowId: uspRowId('Device.Ethernet.Interface.3.'),
      currentBitRate: isUp ? 1000 : 0,
    );

Future<void> _open(WidgetTester tester, EthernetPortUIModel port) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showEthernetPortDetailDialog(context, port),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ],
  );
  await tester.pumpWidget(MaterialApp.router(
    theme: _testTheme,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: router,
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a port that is up never says it has no connected devices',
      (tester) async {
    await _open(tester, _lanPort(isUp: true));

    expect(find.text('LAN 3'), findsOneWidget);
    expect(find.text('No connected devices'), findsNothing);
  });

  testWidgets('a port that is down says it has no connected devices',
      (tester) async {
    await _open(tester, _lanPort(isUp: false));

    expect(find.text('No connected devices'), findsOneWidget);
  });
}
