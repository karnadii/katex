import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:katex_widgets/src/render/box_painter.dart';
import 'package:katex_layout/katex_layout.dart';

/// Lays a formula out again within a width in em.
typedef MathWrapper = BoxNode Function(double maxWidthEm);

/// What the size of a formula depends on. A change lays it out again.
///
/// `box` is the formula without a width limit. The lengths are in logical
/// pixels, except for `inkPadEm`.
typedef MathGeometry = ({
  BoxNode box,
  double fontSize,
  bool softWrap,
  double? maxWidth,
  double? minShrinkScale,
  double inkPadEm,
});

/// What only the looks of a formula depend on. A change paints it again.
typedef MathInk = ({
  Color color,
  Color? haloColor,
  double haloWidth,
  List<String> fontFamilyFallback,
  MathAnimationMode animationMode,
  Animation<double>? progress,
});

/// The render object behind every widget of this package.
///
/// It wraps and shrinks the formula during its own layout, instead of with a
/// `LayoutBuilder` and a `FittedBox`, so it can also tell its parent its
/// intrinsic size and its baseline.
class MathLeaf extends LeafRenderObjectWidget {
  /// Creates the widget.
  const MathLeaf({
    required this.geometry,
    required this.ink,
    required this.wrap,
    required this.label,
    super.key,
  });

  /// What the size depends on.
  final MathGeometry geometry;

  /// What only the looks depend on.
  final MathInk ink;

  /// Lays the formula of [geometry] out again within a width.
  final MathWrapper wrap;

  /// What a screen reader says.
  final String label;

  @override
  RenderMath createRenderObject(BuildContext context) =>
      RenderMath(geometry: geometry, ink: ink, wrap: wrap, label: label);

  @override
  void updateRenderObject(BuildContext context, RenderMath renderObject) {
    renderObject
      ..wrap = wrap
      ..geometry = geometry
      ..ink = ink
      ..label = label;
  }
}

/// See [MathLeaf].
class RenderMath extends RenderBox {
  /// Creates the render object.
  RenderMath({
    required MathGeometry geometry,
    required MathInk ink,
    required this.wrap,
    required String label,
  }) : _geometry = geometry,
       _ink = ink,
       _label = label;

  /// Lays the formula of [geometry] out again within a width.
  ///
  /// Not compared: it belongs to the `box` of [geometry], which is another one
  /// whenever this would give another result.
  MathWrapper wrap;

  /// What the size depends on.
  MathGeometry get geometry => _geometry;
  MathGeometry _geometry;
  set geometry(MathGeometry value) {
    if (value == _geometry) return;
    _geometry = value;
    markNeedsLayout();
  }

  /// What only the looks depend on.
  MathInk get ink => _ink;
  MathInk _ink;
  set ink(MathInk value) {
    if (value == _ink) return;
    if (attached) {
      _ink.progress?.removeListener(markNeedsPaint);
      value.progress?.addListener(markNeedsPaint);
    }
    _ink = value;
    _painter?.dispose();
    _painter = null;
    markNeedsPaint();
  }

  /// What a screen reader says.
  String get label => _label;
  String _label;
  set label(String value) {
    if (value == _label) return;
    _label = value;
    markNeedsSemanticsUpdate();
  }

  /// The painter of the current layout. It caches the text it lays out.
  @visibleForTesting
  KatexBoxPainter get painter => _painter ??= KatexBoxPainter(
    _line.box,
    fontSize: _line.fontSize,
    color: _ink.color,
    inkPadEm: _geometry.inkPadEm,
    haloColor: _ink.haloColor,
    haloWidth: _ink.haloWidth,
    fontFamilyFallback: _ink.fontFamilyFallback,
    animationMode: _ink.animationMode,
    progress: _ink.progress,
  );
  KatexBoxPainter? _painter;

  @override
  void dispose() {
    _painter?.dispose();
    super.dispose();
  }

  /// The result of [performLayout].
  late _Fitted _line;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _ink.progress?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _ink.progress?.removeListener(markNeedsPaint);
    super.detach();
  }

  /// The formula as it is shown where [available] logical pixels are free.
  _Fitted _fit(double available) {
    final (:box, :fontSize, :softWrap, :maxWidth, :minShrinkScale, :inkPadEm) =
        _geometry;
    final budget = maxWidth ?? (softWrap ? available : double.infinity);
    // A budget that cannot be met is none: the formula overflows on one line,
    // rather than having a line for every letter.
    if (!budget.isFinite || budget <= 0 || fontSize <= 0) {
      return _Fitted(box, fontSize, inkPadEm);
    }
    final budgetEm = budget / fontSize - 2 * inkPadEm;
    final wrapped = budgetEm > 0 && box.width > budgetEm ? wrap(budgetEm) : box;
    final fitted = _Fitted(wrapped, fontSize, inkPadEm);
    if (minShrinkScale == null || fitted.size.width <= budget) return fitted;
    final scale = budget / fitted.size.width;
    return scale < minShrinkScale
        ? fitted
        : _Fitted(wrapped, fontSize * scale, inkPadEm);
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    final (
      box: _,
      :fontSize,
      :softWrap,
      :maxWidth,
      :minShrinkScale,
      :inkPadEm,
    ) = _geometry;
    if (!softWrap || maxWidth != null) return _fit(double.infinity).size.width;
    // Every part that cannot be broken on a line of its own.
    final narrowest = _Fitted(wrap(0), fontSize, inkPadEm).size.width;
    return narrowest * (minShrinkScale ?? 1);
  }

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _fit(double.infinity).size.width;

  @override
  double computeMinIntrinsicHeight(double width) => _fit(width).size.height;

  @override
  double computeMaxIntrinsicHeight(double width) => _fit(width).size.height;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(_fit(constraints.maxWidth).size);

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => _fit(constraints.maxWidth).baseline;

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _line.baseline;

  @override
  void performLayout() {
    _line = _fit(constraints.maxWidth);
    _painter?.dispose();
    _painter = null;
    size = constraints.constrain(_line.size);
  }

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    painter.paint(canvas, size);
    canvas.restore();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..label = _label
      ..textDirection = TextDirection.ltr;
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('tex', _label))
      ..add(DoubleProperty('fontSize', _geometry.fontSize))
      ..add(ColorProperty('color', _ink.color));
  }
}

/// A formula at the font size it is painted at.
class _Fitted {
  const _Fitted(this.box, this.fontSize, this.inkPadEm);

  final BoxNode box;
  final double fontSize;
  final double inkPadEm;

  Size get size => boxSizePxPadded(box, fontSize, padEm: inkPadEm);

  /// How far below the top the baseline of the first line is.
  double get baseline => math.max(0, (box.height + inkPadEm) * fontSize);
}
