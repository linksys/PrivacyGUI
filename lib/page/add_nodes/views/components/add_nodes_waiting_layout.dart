import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';
import 'package:ui_kit_library/ui_kit.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene_spec.dart';

/// The geometry of the add-nodes waiting screens (#2119).
///
/// A waiting screen holds still while the flow runs: the motion, the words
/// and the rows stay where they first appeared, from one waiting phase to the
/// next and as rows arrive. Two things make that so:
/// - every part above the rows keeps one height on every waiting screen
///   ([motionSlotHeight], and [AddNodesReservedHeight] for the words and the
///   action), so the column does not change height when a line or a button
///   comes and goes;
/// - [AddNodesWaitingFrame] places that column once and does not move it again
///   as the rows below or beside it grow.
///
/// Given at least [twoColumnMinWidth] of the page's width, the content's and
/// not the window's, a session's screen puts the rows in a column of their own
/// beside the motion, which scrolls on its own; given less, the rows are under
/// the words, as one column. The two columns have fixed widths, so that width
/// is where they first fit, and the view tests check that they do there in
/// every shipped locale.
abstract final class AddNodesWaitingLayoutSpec {
  /// The column with the motion, the words and the action, beside the rows.
  /// Wider than the scene ([MeshSceneSpec.width]), so the scene never
  /// shrinks in it.
  static const motionColumnWidth = 360.0;

  /// The column of rows: room for a row's image, its MAC and its state.
  static const rowsColumnWidth = 400.0;

  /// Between the two columns.
  static const columnGap = AppSpacing.xxxl;

  /// The width two columns need, from which a session's screen lays them out.
  static const twoColumnMinWidth =
      motionColumnWidth + columnGap + rowsColumnWidth;

  /// The column of a one-column waiting screen, at its widest.
  static const singleColumnMaxWidth = 480.0;

  /// The motion's box on every waiting screen: the tallest motion's. The scan
  /// rings are taller than the scene, and PnP goes from one to the other on
  /// every run, so a box of the motion's own height would move everything
  /// below it.
  static double get motionSlotHeight =>
      math.max(AddNodesScanRingsSpec.boxSize, MeshSceneSpec.height);

  /// How far below the top of the motion's box the rows column starts: level
  /// with the top of the routers drawn in it. Both motions centre a router
  /// image of the same size in the box (the rings round theirs, the scene its
  /// pair), so the routers' top is the same whichever is on show, and the rows
  /// do not move when one becomes the other.
  static double get rowsTopInset {
    assert(AddNodesScanRingsSpec.deviceSize == MeshSceneSpec.deviceSize,
        'Both motions draw their routers at one size.');
    return (motionSlotHeight - MeshSceneSpec.deviceSize) / 2;
  }
}

/// [child], in a box as tall as the tallest of [child] and [reserve].
///
/// The reserve holds what the box may show on another screen: every title a
/// waiting screen can have, say, so the box is as tall on each of them, in
/// whatever language. A reserved widget is laid out for its height only. It is
/// not painted, takes no taps and no keyboard focus, says nothing to a screen
/// reader, runs no animation, and finders do not see it, as with `Offstage`,
/// so a hidden button is no second button.
class AddNodesReservedHeight extends StatelessWidget {
  const AddNodesReservedHeight({
    super.key,
    required this.child,
    required this.reserve,
  });

  /// What the box shows, at its top and the full width.
  final Widget child;

  /// What the box keeps room for.
  final List<Widget> reserve;

  @override
  Widget build(BuildContext context) => Stack(
        alignment: Alignment.topCenter,
        children: [
          SizedBox(width: double.infinity, child: child),
          for (final reserved in reserve)
            _Reserved(
              // Focus is not the render tree's: a reserved button would
              // still be a Tab stop without this.
              child: ExcludeFocus(
                child: TickerMode(enabled: false, child: reserved),
              ),
            ),
        ],
      );
}

/// Takes the room of [child] and shows none of it.
class _Reserved extends SingleChildRenderObjectWidget {
  const _Reserved({required Widget super.child});

  @override
  SingleChildRenderObjectElement createElement() => _ReservedElement(this);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderReserved();
}

/// Hides its subtree from finders, as `Offstage` does: it is not on screen.
class _ReservedElement extends SingleChildRenderObjectElement {
  _ReservedElement(super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {}
}

/// Laid out as its child is, and nothing else: no paint, no hit, no semantics.
class _RenderReserved extends RenderProxyBox {
  @override
  void paint(PaintingContext context, Offset offset) {}

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => false;

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {}
}

/// Places a waiting screen in the page's viewport and keeps it there.
///
/// One column ([side] null): [main] is centred in the viewport when it is first
/// laid out, and stays at that height afterwards. Rows that arrive later make
/// it taller downwards, so nothing above them moves, and the page scrolls once
/// it no longer fits. A new viewport size, text scale or language centres it
/// again, as each changes how tall it is.
///
/// Two columns: [main] is centred in the viewport by its own height, which is
/// the same on every waiting screen, and [side] starts level with the top of
/// the routers in the motion ([AddNodesWaitingLayoutSpec.rowsTopInset] below
/// [main]'s top) and may reach the viewport's bottom. The two are centred across the width as
/// one group, [AddNodesWaitingLayoutSpec.columnGap] apart, the motion's
/// column on the reading side: on the left, and on the right in a
/// right-to-left language.
///
/// [viewportHeight] is the height the page centres its content in: 0 when it
/// has none, and then the screen sits at the top.
class AddNodesWaitingFrame extends MultiChildRenderObjectWidget {
  AddNodesWaitingFrame({
    super.key,
    required Widget main,
    Widget? side,
    required this.viewportHeight,
  })  : twoColumns = side != null,
        super(children: [main, if (side != null) side]);

  final double viewportHeight;

  /// Whether a side column was given: the layout the screen took, for the
  /// view tests to read.
  final bool twoColumns;

  /// What the one column's height depends on besides its content and the
  /// viewport: a change of either places it again.
  static Object _anchorContext(BuildContext context) => (
        MediaQuery.textScalerOf(context),
        Localizations.maybeLocaleOf(context),
      );

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWaitingFrame(
        viewportHeight: viewportHeight,
        textDirection: Directionality.of(context),
        anchorContext: _anchorContext(context),
      );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderWaitingFrame)
      ..viewportHeight = viewportHeight
      ..textDirection = Directionality.of(context)
      ..anchorContext = _anchorContext(context);
  }
}

class _WaitingFrameParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderWaitingFrame extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _WaitingFrameParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _WaitingFrameParentData> {
  _RenderWaitingFrame({
    required double viewportHeight,
    required TextDirection textDirection,
    required Object anchorContext,
  })  : _viewportHeight = viewportHeight,
        _textDirection = textDirection,
        _anchorContext = anchorContext;

  double _viewportHeight;
  set viewportHeight(double value) {
    if (value == _viewportHeight) return;
    _viewportHeight = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  Object _anchorContext;
  set anchorContext(Object value) {
    if (value == _anchorContext) return;
    _anchorContext = value;
    markNeedsLayout();
  }

  /// Where the one column's top was put, and what it was put there for: the
  /// width, the viewport height and [_anchorContext].
  double? _anchoredTop;
  Object? _anchoredFor;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _WaitingFrameParentData) {
      child.parentData = _WaitingFrameParentData();
    }
  }

  @override
  void performLayout() {
    assert(constraints.hasBoundedWidth,
        'A waiting screen is laid out in a page of bounded width.');
    final width = constraints.maxWidth;
    final viewport = _viewportHeight;
    final main = firstChild!;
    final side = childAfter(main);

    if (side == null) {
      final columnWidth =
          math.min(width, AddNodesWaitingLayoutSpec.singleColumnMaxWidth);
      main.layout(BoxConstraints.tightFor(width: columnWidth),
          parentUsesSize: true);
      final key = (width, viewport, _anchorContext);
      if (_anchoredTop == null || _anchoredFor != key) {
        _anchoredTop = math.max(0, (viewport - main.size.height) / 2);
        _anchoredFor = key;
      }
      final top = _anchoredTop!;
      (main.parentData! as _WaitingFrameParentData).offset =
          Offset((width - columnWidth) / 2, top);
      size = constraints
          .constrain(Size(width, math.max(viewport, top + main.size.height)));
      return;
    }

    // Two columns: placed by the main column alone, which keeps one height.
    assert(width >= AddNodesWaitingLayoutSpec.twoColumnMinWidth,
        'Two columns are laid out only where they fit.');
    _anchoredTop = null;
    _anchoredFor = null;
    const mainWidth = AddNodesWaitingLayoutSpec.motionColumnWidth;
    const sideWidth = AddNodesWaitingLayoutSpec.rowsColumnWidth;
    main.layout(const BoxConstraints.tightFor(width: mainWidth),
        parentUsesSize: true);
    final height = math.max(viewport, main.size.height);
    final top = (height - main.size.height) / 2;
    final inset = AddNodesWaitingLayoutSpec.rowsTopInset;
    side.layout(
      BoxConstraints(
        minWidth: sideWidth,
        maxWidth: sideWidth,
        // To the viewport's bottom; no shorter than the rest of the main
        // column when the viewport is shorter than that.
        maxHeight: math.max(height - top, main.size.height) - inset,
      ),
      parentUsesSize: true,
    );
    final left = math.max(
        0.0, (width - AddNodesWaitingLayoutSpec.twoColumnMinWidth) / 2);
    final right = left + AddNodesWaitingLayoutSpec.twoColumnMinWidth;
    // The motion's column on the reading side.
    final ltr = _textDirection == TextDirection.ltr;
    (main.parentData! as _WaitingFrameParentData).offset =
        Offset(ltr ? left : right - mainWidth, top);
    (side.parentData! as _WaitingFrameParentData).offset =
        Offset(ltr ? right - sideWidth : left, top + inset);
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
