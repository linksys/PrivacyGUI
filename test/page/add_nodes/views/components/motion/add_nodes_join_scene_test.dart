import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_device_image.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_join_scene.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_painters.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';

/// Two routers drawn by different measures (#2120), so a scene that took the
/// controller's for the node's, or the reverse, draws something else.
final _controller = AddNodesRouterArt(
  motion: addNodesRouterArt(modelNumber: '').motion,
  row: addNodesRouterArt(modelNumber: '').row,
  bodyWidthFraction: 0.30,
);
final _node = AddNodesRouterArt(
  motion: addNodesRouterArt(modelNumber: '').motion,
  row: addNodesRouterArt(modelNumber: '').row,
  bodyWidthFraction: 0.50,
);

Future<void> _pump(WidgetTester tester, AddNodesMotion beat) async {
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      // One still frame per beat: no tickers left running.
      data: const MediaQueryData(disableAnimations: true),
      child: Center(
        child:
            AddNodesJoinScene(beat: beat, controller: _controller, node: _node),
      ),
    ),
  ));
}

T _painter<T extends CustomPainter>(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<T>()
    .single;

void main() {
  testWidgets('the arcs leave the controller\'s body and reach the node\'s',
      (tester) async {
    await _pump(tester, AddNodesMotion.finding);

    final arcs = _painter<AddNodesArcsPainter>(tester);
    expect(arcs.startRadius, AddNodesJoinSceneSpec.arcStartRadius(0.30));
    expect(arcs.endRadius, AddNodesJoinSceneSpec.arcEndRadius(0.50));
  });

  testWidgets('the dots run from the controller\'s body to the node\'s',
      (tester) async {
    await _pump(tester, AddNodesMotion.handingOver);

    final packets = _painter<AddNodesPacketsPainter>(tester);
    expect(packets.linkLength, AddNodesJoinSceneSpec.linkLength(0.30, 0.50));
    // The length alone cannot tell the two routers apart: it is the same with
    // them swapped. Where the dots start can: by the controller's body.
    final scene = tester.getTopLeft(find.byType(AddNodesJoinScene));
    final box = tester.getTopLeft(find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is AddNodesPacketsPainter));
    expect(
        box.dx - scene.dx,
        closeTo(
            AddNodesJoinSceneSpec.linkStartX(0.30) -
                AddNodesJoinSceneSpec.packetHaloRadius,
            0.01));
    expect(AddNodesJoinSceneSpec.linkStartX(0.30),
        isNot(AddNodesJoinSceneSpec.linkStartX(0.50)),
        reason: 'the premise: the other body would start it elsewhere');
  });

  test('a painter repaints when its geometry changes', () {
    const still = AlwaysStoppedAnimation(0.0);
    const color = Color(0xFF0000FF);
    AddNodesArcsPainter arcs(double start, double end) => AddNodesArcsPainter(
        progress: still, color: color, startRadius: start, endRadius: end);
    expect(arcs(10, 100).shouldRepaint(arcs(10, 100)), isFalse);
    expect(arcs(10, 100).shouldRepaint(arcs(12, 100)), isTrue);
    expect(arcs(10, 100).shouldRepaint(arcs(10, 90)), isTrue);

    AddNodesPacketsPainter packets(double length) => AddNodesPacketsPainter(
        progress: still, color: color, linkLength: length);
    expect(packets(80).shouldRepaint(packets(80)), isFalse);
    expect(packets(80).shouldRepaint(packets(70)), isTrue);
  });
}
