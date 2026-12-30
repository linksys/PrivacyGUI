import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_router_art.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene_spec.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene_painters.dart';

/// Two routers drawn by different measures (#2120), so a scene that took the
/// controller's for the node's, or the reverse, draws something else.
final _controller = MeshRouterArt(
  motion: meshRouterArt(modelNumber: '').motion,
  row: meshRouterArt(modelNumber: '').row,
  bodyWidthFraction: 0.30,
);
final _node = MeshRouterArt(
  motion: meshRouterArt(modelNumber: '').motion,
  row: meshRouterArt(modelNumber: '').row,
  bodyWidthFraction: 0.50,
);

Future<void> _pump(WidgetTester tester, MeshSceneBeat beat) async {
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      // One still frame per beat: no tickers left running.
      data: const MediaQueryData(disableAnimations: true),
      child: Center(
        child: MeshScene(beat: beat, controller: _controller, node: _node),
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
    await _pump(tester, MeshSceneBeat.finding);

    final arcs = _painter<MeshArcsPainter>(tester);
    expect(arcs.startRadius, MeshSceneSpec.arcStartRadius(0.30));
    expect(arcs.endRadius, MeshSceneSpec.arcEndRadius(0.50));
  });

  testWidgets('the dots run from the controller\'s body to the node\'s',
      (tester) async {
    await _pump(tester, MeshSceneBeat.handingOver);

    final packets = _painter<MeshPacketsPainter>(tester);
    expect(packets.linkLength, MeshSceneSpec.linkLength(0.30, 0.50));
    // The length alone cannot tell the two routers apart: it is the same with
    // them swapped. Where the dots start can: by the controller's body.
    final scene = tester.getTopLeft(find.byType(MeshScene));
    final box = tester.getTopLeft(find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is MeshPacketsPainter));
    expect(
        box.dx - scene.dx,
        closeTo(MeshSceneSpec.linkStartX(0.30) - MeshSceneSpec.packetHaloRadius,
            0.01));
    expect(
        MeshSceneSpec.linkStartX(0.30), isNot(MeshSceneSpec.linkStartX(0.50)),
        reason: 'the premise: the other body would start it elsewhere');
  });

  test('a painter repaints when its geometry changes', () {
    const still = AlwaysStoppedAnimation(0.0);
    const color = Color(0xFF0000FF);
    MeshArcsPainter arcs(double start, double end) => MeshArcsPainter(
        progress: still, color: color, startRadius: start, endRadius: end);
    expect(arcs(10, 100).shouldRepaint(arcs(10, 100)), isFalse);
    expect(arcs(10, 100).shouldRepaint(arcs(12, 100)), isTrue);
    expect(arcs(10, 100).shouldRepaint(arcs(10, 90)), isTrue);

    MeshPacketsPainter packets(double length) =>
        MeshPacketsPainter(progress: still, color: color, linkLength: length);
    expect(packets(80).shouldRepaint(packets(80)), isFalse);
    expect(packets(80).shouldRepaint(packets(70)), isTrue);
  });

  // #2117: the reset cleanup's beats.
  group('the reset cleanup', () {
    double nodeOpacity(WidgetTester tester) =>
        tester.widget<Opacity>(find.byKey(MeshScene.nodeKey)).opacity;

    testWidgets('resetting sends dots out to a solid node', (tester) async {
      await _pump(tester, MeshSceneBeat.resetting);

      expect(_painter<MeshPacketsPainter>(tester).towardsController, isFalse);
      expect(nodeOpacity(tester), 1.0);
    });

    testWidgets('leaving fades the node', (tester) async {
      await _pump(tester, MeshSceneBeat.leaving);

      expect(nodeOpacity(tester), MeshSceneSpec.ghostOpacity);
    });

    testWidgets('removed holds the faded node', (tester) async {
      await _pump(tester, MeshSceneBeat.removed);

      expect(nodeOpacity(tester), MeshSceneSpec.ghostOpacity);
    });

    testWidgets('not all removed brings the node back', (tester) async {
      await _pump(tester, MeshSceneBeat.notAllRemoved);

      expect(nodeOpacity(tester), 1.0);
    });

    testWidgets('leaving after resetting fades over leaveMs', (tester) async {
      Widget scene(MeshSceneBeat beat) => MaterialApp(
            home: Center(
              child:
                  MeshScene(beat: beat, controller: _controller, node: _node),
            ),
          );
      await tester.pumpWidget(scene(MeshSceneBeat.resetting));
      await tester.pumpWidget(scene(MeshSceneBeat.leaving));
      expect(nodeOpacity(tester), 1.0);

      await tester
          .pump(const Duration(milliseconds: MeshSceneSpec.leaveMs ~/ 2));
      expect(nodeOpacity(tester),
          allOf(lessThan(1.0), greaterThan(MeshSceneSpec.ghostOpacity)));

      await tester.pump(const Duration(milliseconds: MeshSceneSpec.leaveMs));
      expect(nodeOpacity(tester), MeshSceneSpec.ghostOpacity);
      // The loops repeat for ever; leave nothing ticking.
      await tester.pumpWidget(const SizedBox());
    });

    test('only removed and not all removed end the cleanup', () {
      expect(MeshSceneBeat.resetting.isEnding, isFalse);
      expect(MeshSceneBeat.leaving.isEnding, isFalse);
      expect(MeshSceneBeat.removed.isEnding, isTrue);
      expect(MeshSceneBeat.notAllRemoved.isEnding, isTrue);
    });
  });
}
