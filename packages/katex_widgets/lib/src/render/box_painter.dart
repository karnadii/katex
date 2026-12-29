/// A Flutter [CustomPainter] that paints the backend-agnostic box tree
/// ([BoxNode]) produced by the pure-Dart `katex_layout` package onto a [Canvas].
///
/// This is the Flutter rendering path described in `PLAN.md` (milestone 5). It
/// is a *pure consumer* of the box tree (T-009/T-010) — it never parses or
/// builds anything. It mirrors the SVG serializer (T-012) so the two backends
/// agree on layout:
///  * [GlyphNode] → a [TextPainter] placed on its baseline (with skew applied
///    as a horizontal nudge, like the serializer).
///  * [RuleNode] → a filled [Canvas.drawRect].
///  * [HBoxNode] / [SpanNode] children → laid out left-to-right (x advances by
///    child width); [KernNode]s just advance x.
///  * [VListNode] → children placed at their resolved downward shifts
///    ([VListNode.positions]) — exactly the convention the serializer uses.
///  * [SpanNode] → applies its color to descendants.
///  * [SvgPathNode] → the SVG `d` path is parsed to a [Path] and filled via
///    [Canvas.drawPath], with the path's viewBox mapped onto the node's box
///    (honoring [SvgPreserveAspectRatio]); this draws `\sqrt` surds and stacked
///    stretchy delimiters.
///
/// ## Coordinate system
/// Box dimensions are in **em** (relative to the baseline). The painter
/// converts em → logical pixels by multiplying by `fontSize` (pixels per em).
/// The painter's origin is the top-left of the root box; the root baseline is
/// at `y = root.height * fontSize`. Flutter's y-axis (like SVG's) points
/// *down*, so a child placed `dy` em **below** the baseline moves
/// `+dy * fontSize` in y. The painter walks the tree carrying a current
/// `(x, baselineY)` in pixels.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:katex_widgets/src/font_mapping.dart';
import 'package:katex_widgets/src/render/text_run_painter.dart';
import 'package:katex_layout/katex_layout.dart';

/// How an animated render reveals the formula as its `progress` runs 0 → 1.
///
/// Drives [KatexBoxPainter.animationMode] (and the high-level `AnimatedMath`
/// widget). [none] is the default and paints the whole formula immediately.
final class MathAnimationMode {
  const MathAnimationMode._(this.name);

  /// Paint the whole formula at once — no animation.
  static const none = MathAnimationMode._('none');

  /// Wipe the formula in from its **left** edge to its right, with a soft
  /// fading leading edge.
  static const leftToRight = MathAnimationMode._('leftToRight');

  /// Wipe the formula in from its **right** edge to its left, with a soft
  /// fading leading edge.
  static const rightToLeft = MathAnimationMode._('rightToLeft');

  /// Fade the whole formula in uniformly, transparent → opaque.
  static const fadeIn = MathAnimationMode._('fadeIn');

  /// The name of the constant.
  final String name;

  @override
  String toString() => 'MathAnimationMode.$name';
}

/// The intrinsic pixel size of [root] painted at [fontSize] pixels per em.
///
/// Width is `root.width * fontSize`; height spans from the top of the box
/// (height above the baseline) to the bottom (depth below):
/// `(root.height + root.depth) * fontSize`. The widget layer (T-017) uses this
/// to size itself.
Size boxSizePx(BoxNode root, double fontSize) {
  final w = root.width * fontSize;
  final h = (root.height + root.depth) * fontSize;
  return Size(w < 0 ? 0 : w, h < 0 ? 0 : h);
}

/// [boxSizePx] grown by [KatexBoxPainter.inkOverflowPadEm] on every side. Use this as the
/// canvas/widget size whenever painting with `KatexBoxPainter(inkPadEm: …)`.
Size boxSizePxPadded(
  BoxNode root,
  double fontSize, {
  double padEm = KatexBoxPainter.inkOverflowPadEm,
}) {
  final s = boxSizePx(root, fontSize);
  final p = padEm * fontSize;
  return Size(s.width + 2 * p, s.height + 2 * p);
}

/// Counts the individually-revealable leaf elements in [node] — the same units
/// the per-element reveal animation steps through (each [GlyphNode],
/// [RuleNode], [SvgPathNode], [ImageNode], and one per [EncloseNode] for its
/// decorations).
///
/// Must stay in lock-step with `KatexBoxPainter._collect`'s leaf set. Used by
/// `AnimatedMath` to size a step-paced reveal (`N × stepDuration`).
int countRevealableLeaves(BoxNode node) {
  if (node is RuleNode && (node.width <= 0 || node.height + node.depth <= 0)) {
    return 0;
  }
  if (node is SpanNode && node.color == 'transparent') return 0;
  switch (node) {
    case GlyphNode():
    case RuleNode():
    case SvgPathNode():
    case ImageNode():
    case TextRunNode():
      return 1;
    case KernNode():
      return 0;
    case HBoxNode():
      return node.children.fold(0, (s, c) => s + countRevealableLeaves(c));
    case SpanNode():
      return node.children.fold(0, (s, c) => s + countRevealableLeaves(c));
    case VListNode():
      return node.positions.fold(0, (s, p) => s + countRevealableLeaves(p.box));
    case EncloseNode():
      // One op for the frame/fill/strike decorations, plus the child's leaves.
      return 1 + countRevealableLeaves(node.child);
    case _:
      // Of a later release of katex_layout, which this one cannot paint.
      return 0;
  }
}

/// Paints a [BoxNode] tree onto a [Canvas].
///
/// Pass the root [BoxNode], a [fontSize] (logical pixels per em — e.g. 20–44),
/// and an optional base [color] used where no enclosing [SpanNode] sets one.
final class KatexBoxPainter extends CustomPainter {
  /// Creates a painter for [root].
  ///
  /// When [animationMode] is not [MathAnimationMode.none], pass [progress] —
  /// an [Animation] (0 → 1) — and the painter reveals the formula accordingly,
  /// repainting itself on each tick (it is wired as the painter's `repaint`
  /// listenable). A `null` [progress] is treated as fully revealed (1.0).
  KatexBoxPainter(
    this.root, {
    required this.fontSize,
    this.color = const Color(0xFF000000),
    this.inkPadEm = 0.0,
    this.animationMode = MathAnimationMode.none,
    this.progress,
    this.haloColor,
    this.haloWidth = 3.0,
    this.fontFamilyFallback = const <String>[],
  }) : super(repaint: progress);

  /// The root of the box tree to paint.
  final BoxNode root;

  /// Logical pixels per em.
  final double fontSize;

  /// The base color used when no enclosing [SpanNode] sets a color.
  final Color color;

  /// The size [root] takes at [fontSize], with the padding of [inkPadEm].
  Size get size => boxSizePxPadded(root, fontSize, padEm: inkPadEm);

  /// How the formula is revealed as [progress] runs 0 → 1. Defaults to
  /// [MathAnimationMode.none] (paint everything at once).
  final MathAnimationMode animationMode;

  /// The reveal progress (0 → 1) for [animationMode]. `null` means fully
  /// revealed. Also serves as the painter's `repaint` listenable.
  final Animation<double>? progress;

  /// An [inkPadEm] that is enough for every formula.
  static const double inkOverflowPadEm = 0.08;

  /// Extra padding (in em) added on every side before painting, so glyph/SVG
  /// ink that overflows the metric box (bold-glyph overshoot, brace SVG, deep
  /// `\cfrac` denominators) is not clipped. Mirrors the SVG serializer's
  /// content-overflow pad. The painter shifts its origin by
  /// `inkPadEm * fontSize`, and [size] includes it. [inkOverflowPadEm] is
  /// enough for every formula.
  final double inkPadEm;

  /// Optional contrasting colour drawn as a glyph-level stroke *behind* every
  /// item in the formula.
  ///
  /// Pass the plot's background colour so a label stays readable when it
  /// crosses a curve, grid line, or axis. Set `null` (the default) to skip
  /// the halo pass entirely.
  ///
  /// The halo is a stroke pass in the contrasting colour, then the normal
  /// fill pass on top.
  final Color? haloColor;

  /// Halo stroke width in **logical pixels** (not em). Ignored when
  /// [haloColor] is `null`. Defaults to `3.0`.
  final double haloWidth;

  /// The fonts to try first for text the KaTeX fonts have no glyphs for, before
  /// the ones of the platform.
  ///
  /// Lay [root] out with a [flutterTextRunMeasurer] of the same list, or the
  /// text will not fit its place.
  final List<String> fontFamilyFallback;

  // Cache of laid-out TextPainters keyed by (text, family, variant, size, rgb)
  // so repeated glyphs (and repaints with the same content) reuse layout work.
  final Map<_GlyphKey, TextPainter> _glyphCache = {};

  // Cache of the *stroked* TextPainters used by the halo pass. Separate from
  // `_glyphCache` because the stroke paint changes the rendered style, and a
  // stroked painter must never be reused for the fill pass.
  final Map<_GlyphKey, TextPainter> _haloGlyphCache = {};

  /// Releases native paragraphs retained between paint passes.
  void dispose() {
    for (final cache in [_glyphCache, _haloGlyphCache]) {
      for (final painter in cache.values) {
        painter.dispose();
      }
      cache.clear();
    }
  }

  /// Current reveal fraction, clamped to [0, 1]; 1.0 when there is no
  /// [progress] animation attached.
  double get _t => (progress?.value ?? 1.0).clamp(0.0, 1.0);

  /// How many element *slots* a single element takes to fade in.
  ///
  /// Each element owns a `1/N` slice of the timeline by its reveal rank; this
  /// is the width of its fade in those slot-units. At `1.0`, element `k`
  /// finishes fading exactly as element `k + 1` begins — one element active at
  /// a time, and the last element completes precisely at `t == 1` (no
  /// end-of-timeline pop). The real-time fade per element is therefore
  /// `totalDuration / N`, so spacing the controller's duration as `N × step`
  /// (see `AnimatedMath.stepDuration`) yields exactly one element per `step`.
  static const double _kFadeSlots = 1;

  @override
  void paint(Canvas canvas, Size size) {
    final pad = inkPadEm * fontSize;
    final baselineY = root.height * fontSize + pad;
    final t = _t;
    final hasHalo = haloColor != null && haloWidth > 0;

    // Fast path: no animation, or finished. This is also the pixel-correct
    // final frame (drawn in the tree's natural z-order).
    if (animationMode == MathAnimationMode.none || t >= 1.0) {
      if (hasHalo) _paintHaloPass(canvas, pad, baselineY);
      _paintNode(canvas, root, pad, baselineY, color, _PaintPass.fill);
      return;
    }
    if (t <= 0.0) {
      // Fully hidden — paint nothing (but the box still occupies its size).
      return;
    }

    if (hasHalo) {
      _paintReveal(canvas, pad, baselineY, t, _PaintPass.halo);
    }
    _paintReveal(canvas, pad, baselineY, t, _PaintPass.fill);
  }

  void _paintReveal(
    Canvas canvas,
    double pad,
    double baselineY,
    double t,
    _PaintPass pass,
  ) {
    final ops = <_LeafOp>[];
    _collect(root, pad, baselineY, color, ops, pass);
    if (ops.isEmpty) {
      return;
    }
    _assignReveal(ops, animationMode);

    final n = ops.length;
    final isFade = animationMode == MathAnimationMode.fadeIn;
    for (final op in ops) {
      // Each element owns a 1/n slice of the timeline by its reveal rank;
      // `t * n - rank` is its local 0 → 1 progress within that slot.
      final a = isFade
          ? t
          : ((t * n - op.revealStart) / _kFadeSlots).clamp(0.0, 1.0);
      if (a <= 0.0) {
        continue;
      }
      if (a >= 1.0) {
        op.draw(canvas);
      } else {
        // Fade just this element by compositing it through an alpha layer
        // bounded to its own box (cheap — one small layer per fading element).
        canvas.saveLayer(
          op.bounds,
          Paint()..color = Color.fromRGBO(0, 0, 0, a),
        );
        op.draw(canvas);
        canvas.restore();
      }
    }
  }

  /// Assigns each op its integer reveal **rank** (stored in `revealStart`).
  ///
  /// Directional modes order the ops by their left edge (ascending for
  /// [MathAnimationMode.leftToRight], descending for
  /// [MathAnimationMode.rightToLeft]) so they cascade in one at a time;
  /// [MathAnimationMode.fadeIn] leaves every rank at 0 (the whole formula fades
  /// together — the paint loop special-cases it).
  void _assignReveal(List<_LeafOp> ops, MathAnimationMode mode) {
    final n = ops.length;
    if (mode == MathAnimationMode.fadeIn) {
      for (final op in ops) {
        op.revealStart = 0;
      }
      return;
    }
    var order = List<int>.generate(n, (i) => i)
      ..sort((a, b) => ops[a].left.compareTo(ops[b].left));
    if (mode == MathAnimationMode.rightToLeft) {
      order = order.reversed.toList();
    }
    for (var rank = 0; rank < n; rank++) {
      ops[order[rank]].revealStart = rank.toDouble();
    }
  }

  /// Paints the halo (stroke) pass: the whole tree drawn as a stroke in
  /// [haloColor] instead of a fill.
  ///
  /// It walks the same tree as the fill pass, so the halo covers exactly the
  /// same leaves. The pass is an explicit parameter, so painting holds no
  /// mutable state between calls.
  void _paintHaloPass(Canvas canvas, double pad, double baselineY) {
    _paintNode(canvas, root, pad, baselineY, color, _PaintPass.halo);
  }

  // --- Per-element collection (animated reveal) -----------------------------

  /// Walks the tree exactly like [_paintNode], but instead of painting, records
  /// each paintable leaf as a [_LeafOp] (capturing a closure that paints it via
  /// the normal leaf painters). Containers recurse; kerns just advance.
  void _collect(
    BoxNode node,
    double x,
    double baselineY,
    Color currentColor,
    List<_LeafOp> ops,
    _PaintPass pass,
  ) {
    if (currentColor.a == 0) return;
    if (node is RuleNode &&
        (node.width <= 0 || node.height + node.depth <= 0)) {
      return;
    }
    switch (node) {
      case GlyphNode():
        ops.add(
          _leafOp(
            node,
            x,
            baselineY,
            (c) => _paintGlyph(c, node, x, baselineY, currentColor, pass),
          ),
        );
      case RuleNode():
        ops.add(
          _leafOp(
            node,
            x,
            baselineY,
            (c) => _paintRule(c, node, x, baselineY, currentColor, pass),
          ),
        );
      case KernNode():
        break;
      case HBoxNode():
        _collectHorizontal(
          node.children,
          x,
          baselineY,
          currentColor,
          ops,
          pass,
        );
      case SpanNode():
        final spanColor = _parseColor(node.color) ?? currentColor;
        _collectHorizontal(node.children, x, baselineY, spanColor, ops, pass);
      case VListNode():
        for (final pos in node.positions) {
          _collect(
            pos.box,
            x,
            baselineY + pos.shift * fontSize,
            currentColor,
            ops,
            pass,
          );
        }
      case SvgPathNode():
        ops.add(
          _leafOp(
            node,
            x,
            baselineY,
            (c) => _paintSvgPath(c, node, x, baselineY, currentColor, pass),
          ),
        );
      case EncloseNode():
        // The frame/fill/strike decorations reveal as one element tied to the
        // enclose box; the inner content's leaves reveal individually after.
        ops.add(
          _leafOp(
            node,
            x,
            baselineY,
            (c) => _paintEncloseDecorations(
              c,
              node,
              x,
              baselineY,
              currentColor,
              pass,
            ),
          ),
        );
        _collect(node.child, x, baselineY, currentColor, ops, pass);
      case ImageNode():
        ops.add(
          _leafOp(
            node,
            x,
            baselineY,
            (c) => _paintImage(c, node, x, baselineY, currentColor, pass),
          ),
        );
      case TextRunNode():
        ops.add(
          _leafOp(
            node,
            x,
            baselineY,
            (c) => _paintTextRun(c, node, x, baselineY, currentColor, pass),
          ),
        );
      case _:
        break;
    }
  }

  void _collectHorizontal(
    List<BoxNode> children,
    double x,
    double baselineY,
    Color currentColor,
    List<_LeafOp> ops,
    _PaintPass pass,
  ) {
    var cursor = x;
    for (final child in children) {
      if (child is KernNode) {
        cursor += child.width * fontSize;
        continue;
      }
      _collect(child, cursor, baselineY, currentColor, ops, pass);
      cursor += child.width * fontSize;
    }
  }

  /// Builds a [_LeafOp] for [node] at `(x, baselineY)`, with a bounding box (in
  /// px, grown by the ink-overflow pad) used to bound the per-element fade
  /// layer so it doesn't clip ink that overflows the metric box.
  _LeafOp _leafOp(
    BoxNode node,
    double x,
    double baselineY,
    void Function(Canvas canvas) draw,
  ) {
    final p = (inkPadEm > 0 ? inkPadEm : 0.08) * fontSize;
    return _LeafOp(
      left: x,
      bounds: Rect.fromLTRB(
        x - p,
        baselineY - node.height * fontSize - p,
        x + node.width * fontSize + p,
        baselineY + node.depth * fontSize + p,
      ),
      draw: draw,
    );
  }

  /// Paints [node] with its baseline at [baselineY] (px from the top) and its
  /// left edge at [x] (px), inheriting [currentColor].
  void _paintNode(
    Canvas canvas,
    BoxNode node,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    if (currentColor.a == 0) return;
    if (node is RuleNode &&
        (node.width <= 0 || node.height + node.depth <= 0)) {
      return;
    }
    switch (node) {
      case GlyphNode():
        _paintGlyph(canvas, node, x, baselineY, currentColor, pass);
      case RuleNode():
        _paintRule(canvas, node, x, baselineY, currentColor, pass);
      case KernNode():
        // A bare kern has no visual; it only advances x inside an
        // HBoxNode/Span, which the horizontal layout handles.
        break;
      case HBoxNode():
        _paintHorizontal(
          canvas,
          node.children,
          x,
          baselineY,
          currentColor,
          pass,
        );
      case SpanNode():
        _paintSpan(canvas, node, x, baselineY, currentColor, pass);
      case VListNode():
        _paintVList(canvas, node, x, baselineY, currentColor, pass);
      case SvgPathNode():
        _paintSvgPath(canvas, node, x, baselineY, currentColor, pass);
      case EncloseNode():
        _paintEnclose(canvas, node, x, baselineY, currentColor, pass);
      case ImageNode():
        _paintImage(canvas, node, x, baselineY, currentColor, pass);
      case TextRunNode():
        _paintTextRun(canvas, node, x, baselineY, currentColor, pass);
      case _:
        // Of a later release of katex_layout. It keeps its place, empty.
        break;
    }
  }

  // --- Text run -------------------------------------------------------------

  /// Paints a whole [TextRunNode] in one `TextPainter` call.
  ///
  /// This is the point of the node: shaping, bidi reordering and real widths
  /// need the complete string. Handing the run to Flutter's text engine gets
  /// them all, plus the system font fallback for letters KaTeX lacks.
  void _paintTextRun(
    Canvas canvas,
    TextRunNode node,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    final tp = buildTextRunPainter(
      node.text,
      node.size * fontSize,
      color: currentColor,
      rtl: node.rtl,
      font: node.font,
      fontFamilyFallback: fontFamilyFallback,
      foreground: pass == _PaintPass.halo
          ? (Paint()
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = haloWidth
              ..color = haloColor ?? currentColor)
          : null,
    );
    // Place the run on the baseline, matching the glyph path.
    final ascent = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    tp
      ..paint(canvas, Offset(x, baselineY - ascent))
      ..dispose();
  }

  // --- Image (\includegraphics) ---------------------------------------------

  // Real async bitmap loading is OUT OF SCOPE for this backend: the box tree is
  // painted synchronously and has no image cache, so we cannot fetch the URL
  // here. Instead we reserve the correct space (the [ImageNode] already carries
  // the resolved em dimensions) and draw a thin placeholder outline so the
  // layout is faithful. A future ticket can add an async ImageProvider cache.
  void _paintImage(
    Canvas canvas,
    ImageNode node,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    if (pass == _PaintPass.halo) {
      return;
    }
    final left = x;
    // A natural-width image (width == 0) has no reserved horizontal advance in
    // the box tree; draw the placeholder at its (height) square so it is still
    // visible. KaTeX leaves such an image to its intrinsic bitmap width.
    final boxH = (node.height + node.depth) * fontSize;
    final w = node.width > 0 ? node.width * fontSize : boxH;
    final top = baselineY - node.height * fontSize;
    if (w <= 0 || boxH <= 0) {
      return;
    }
    canvas.drawRect(
      Rect.fromLTWH(left, top, w, boxH),
      Paint()
        ..color = currentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  // --- Enclose (frame / fill / strikes) -------------------------------------

  void _paintEnclose(
    Canvas canvas,
    EncloseNode node,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    _paintEncloseDecorations(canvas, node, x, baselineY, currentColor, pass);
    // The content on top.
    _paintNode(canvas, node.child, x, baselineY, currentColor, pass);
  }

  /// Paints only the enclose decorations (frame/fill/strikes/phase) — not the
  /// inner child. Split out so the animated reveal can stagger the child's
  /// leaves separately from the decorations (see [_collect]).
  void _paintEncloseDecorations(
    Canvas canvas,
    EncloseNode node,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    // The enclose decorations are strokes in their own right; haloing them
    // would double their weight without adding contrast. The inner content
    // still gets its halo.
    if (pass == _PaintPass.halo) {
      return;
    }
    // The decorations span the child's box: box-x [x, x+width], box-y
    // [baselineY-height, baselineY+depth]. y grows downward.
    final left = x;
    final right = x + node.width * fontSize;
    final top = baselineY - node.height * fontSize;
    final bottom = baselineY + node.depth * fontSize;
    final hasBox = node.notations.contains(EncloseNotation.box);
    final hasActuarial = node.notations.contains(EncloseNotation.actuarial);

    // Background fill (behind the child).
    final bg = _parseColor(node.backgroundColor);
    if (bg != null) {
      canvas.drawRect(
        Rect.fromLTRB(left, top, right, bottom),
        Paint()
          ..color = bg
          ..style = PaintingStyle.fill,
      );
    }

    // Full frame (box): stroked rect inset by half the border width.
    if (hasBox && node.borderWidth != null) {
      final bw = node.borderWidth! * fontSize;
      final stroke = _parseColor(node.borderColor) ?? currentColor;
      canvas.drawRect(
        Rect.fromLTRB(
          left + bw / 2,
          top + bw / 2,
          right - bw / 2,
          bottom - bw / 2,
        ),
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = bw,
      );
    }

    // Actuarial angle: top border + right border.
    if (hasActuarial && node.borderWidth != null) {
      final bw = node.borderWidth! * fontSize;
      final stroke = _parseColor(node.borderColor) ?? currentColor;
      final paint = Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = bw;
      canvas
        ..drawLine(
          Offset(left, top + bw / 2),
          Offset(right, top + bw / 2),
          paint,
        )
        ..drawLine(
          Offset(right - bw / 2, top),
          Offset(right - bw / 2, bottom),
          paint,
        );
    }

    // Strikes.
    final strikeColor = _parseColor(node.strikeColor) ?? currentColor;
    const strokeWEm = 0.046;
    final strikePaint = Paint()
      ..color = strikeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWEm * fontSize;
    if (node.notations.contains(EncloseNotation.updiagonalstrike)) {
      canvas.drawLine(Offset(left, bottom), Offset(right, top), strikePaint);
    }
    if (node.notations.contains(EncloseNotation.downdiagonalstrike)) {
      canvas.drawLine(Offset(left, top), Offset(right, bottom), strikePaint);
    }
    if (node.notations.contains(EncloseNotation.horizontalstrike)) {
      final y = baselineY - 0.25 * fontSize;
      canvas.drawLine(
        Offset(left, y),
        Offset(right, y),
        Paint()
          ..color = strikeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.08 * fontSize,
      );
    }

    // \phase: the Steinmetz angle — a diagonal stroke down to the bottom-left
    // corner joined to a horizontal stroke along the bottom (mirrors the SVG
    // serializer and the shape KaTeX's `phasePath` SVG produces).
    if (node.notations.contains(EncloseNotation.phase) &&
        node.phaseLineWidth != null) {
      final lw = node.phaseLineWidth! * fontSize;
      final h = (node.height + node.depth) * fontSize;
      final phasePaint = Paint()
        ..color = strikeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = lw;
      canvas
        ..drawLine(
          Offset(left + h / 2, top + lw / 2),
          Offset(left + lw / 2, bottom - lw / 2),
          phasePaint,
        )
        ..drawLine(
          Offset(left, bottom - lw / 2),
          Offset(right, bottom - lw / 2),
          phasePaint,
        );
    }
  }

  // --- SvgPath (stretchy delimiters / sqrt surd) ----------------------------

  void _paintSvgPath(
    Canvas canvas,
    SvgPathNode node,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    if (node.pathData.isEmpty ||
        node.viewBoxWidth <= 0 ||
        node.viewBoxHeight <= 0) {
      return;
    }
    final path = parseSvgPath(node.pathData);

    // Destination rect (pixels): box-x [0,width] and box-y [-height,+depth]
    // relative to the baseline.
    final dstLeft = x;
    final dstTop = baselineY - node.height * fontSize;
    final dstW = node.width * fontSize;
    final dstH = (node.height + node.depth) * fontSize;
    if (dstW <= 0 || dstH <= 0) {
      return;
    }

    final sx = dstW / node.viewBoxWidth;
    final sy = dstH / node.viewBoxHeight;

    canvas
      ..save()
      // Clip to the box so the (slice) overflow of a 400em-wide surd viewBox is
      // cut to the box, exactly like the SVG renderer.
      ..clipRect(Rect.fromLTWH(dstLeft, dstTop, dstW, dstH))
      ..translate(dstLeft, dstTop);

    switch (node.preserveAspectRatio) {
      case SvgPreserveAspectRatio.none:
        // Non-uniform stretch to fill the box.
        canvas.scale(sx, sy);
      case SvgPreserveAspectRatio.xMinYMinSlice:
        // Uniform cover scale, top-left anchored (xMinYMin), overflow clipped.
        final s = sx > sy ? sx : sy;
        canvas.scale(s, s);
      case SvgPreserveAspectRatio.xMaxYMinSlice:
        // Uniform cover scale, top-RIGHT anchored (xMaxYMin), overflow clipped.
        // Shift so the scaled viewBox's right edge meets the box's right edge,
        // keeping the arrowhead at x≈viewBoxWidth visible; the long shaft tail
        // runs off the left and is cut by the clipRect above.
        final s = sx > sy ? sx : sy;
        final dx = dstW - node.viewBoxWidth * s;
        canvas
          ..translate(dx, 0)
          ..scale(s, s);
      case SvgPreserveAspectRatio.xMidYMinSlice:
        // Uniform cover scale, top-CENTER anchored (xMidYMin): used by the
        // center piece of stretchy braces so the central tooth stays centered.
        final s = sx > sy ? sx : sy;
        final dx = (dstW - node.viewBoxWidth * s) / 2;
        canvas
          ..translate(dx, 0)
          ..scale(s, s);
      case _:
        // A value this release does not know: keep the shape, top-left.
        final s = sx < sy ? sx : sy;
        canvas.scale(s, s);
    }

    final paint = Paint()
      ..color = currentColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    if (pass == _PaintPass.halo) {
      // Stroke the same path in the halo colour so the halo follows the
      // surd/brace silhouette rather than boxing it.
      canvas
        ..drawPath(
          path,
          Paint()
            ..color = haloColor ?? currentColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = haloWidth
            ..strokeJoin = StrokeJoin.round
            ..isAntiAlias = true,
        )
        ..restore();
      return;
    }
    canvas
      ..drawPath(path, paint)
      ..restore();
  }

  // --- Glyph ----------------------------------------------------------------

  void _paintGlyph(
    Canvas canvas,
    GlyphNode node,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    final tp = pass == _PaintPass.halo
        ? _haloTextPainterFor(node)
        : _textPainterFor(node, currentColor);
    // A glyph paints at its box origin. `skew`/`italic` are metadata consumed
    // by builders (accent placement, supsub correction) and are baked into the
    // box tree — they must NOT offset the glyph here, or slanted glyphs
    // (math-italic `f`, skew 0.167em) get pushed into following content
    // (overlapping `f'` primes) and misaligned. Mirrors the SVG serializer.
    final dx = x;
    // TextPainter paints from the top-left; shift up by the distance from the
    // text's top to its alphabetic baseline so the glyph baseline lands on
    // baselineY.
    final ascent = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final dy = baselineY - ascent;
    tp.paint(canvas, Offset(dx, dy));
  }

  TextPainter _textPainterFor(GlyphNode node, Color currentColor) {
    final key = _GlyphKey(
      text: node.text,
      family: node.font.cssFamily,
      variant: node.font.variant,
      sizePx: node.size * fontSize,
      colorValue: currentColor.toARGB32(),
    );
    final cached = _glyphCache[key];
    if (cached != null) {
      return cached;
    }
    final style = textStyleFor(
      node.font,
      node.size * fontSize,
      color: currentColor,
    );
    final tp = TextPainter(
      text: TextSpan(text: node.text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    _glyphCache[key] = tp;
    return tp;
  }

  /// The stroked [TextPainter] used by the halo pass.
  ///
  /// The stroke width is in **logical pixels** (not em) so the halo keeps a
  /// constant weight at every font size.
  TextPainter _haloTextPainterFor(GlyphNode node) {
    final halo = haloColor ?? const Color(0xFF000000);
    final key = _GlyphKey(
      text: node.text,
      family: node.font.cssFamily,
      variant: node.font.variant,
      sizePx: node.size * fontSize,
      colorValue: halo.toARGB32(),
    );
    final cached = _haloGlyphCache[key];
    if (cached != null) {
      return cached;
    }
    // `foreground` replaces `color` in a TextStyle, so the stroke paint is
    // the only thing that shows — exactly what the halo pass wants.
    final style = textStyleFor(node.font, node.size * fontSize).copyWith(
      foreground: Paint()
        ..color = halo
        ..style = PaintingStyle.stroke
        ..strokeWidth = haloWidth
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
    final tp = TextPainter(
      text: TextSpan(text: node.text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    _haloGlyphCache[key] = tp;
    return tp;
  }

  // --- Rule -----------------------------------------------------------------

  void _paintRule(
    Canvas canvas,
    RuleNode node,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    final top = baselineY - node.height * fontSize;
    final bottom = baselineY + node.depth * fontSize;
    final left = x;
    final right = x + node.width * fontSize;
    if (node.isDashed) {
      // Dashed line down the long axis (`:` / `\hdashline`). Stroke width = the
      // thin dimension; dash cadence ~3× the stroke (browser-default look).
      final w = right - left;
      final h = bottom - top;
      if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) return;
      final isVertical = h >= w;
      final sw = isVertical ? w : h;
      // Keep the entire line visible even for extreme aspect ratios.
      const maxSegments = 4096;
      final length = isVertical ? h : w;
      final minDash = length / (2 * maxSegments);
      final dash = sw * 3 < minDash ? minDash : sw * 3;
      // In the halo pass the dash is drawn thicker, in the halo colour, so
      // the halo follows the dash pattern (including its gaps) instead of
      // boxing the whole rule.
      final paint = Paint()
        ..color = pass == _PaintPass.halo
            ? (haloColor ?? currentColor)
            : currentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = pass == _PaintPass.halo ? sw + haloWidth : sw;
      final double sx;
      final double sy;
      final double ex;
      final double ey;
      if (isVertical) {
        sx = ex = left + w / 2;
        sy = top;
        ey = bottom;
      } else {
        sy = ey = top + h / 2;
        sx = left;
        ex = right;
      }
      final total = isVertical ? (ey - sy) : (ex - sx);
      final dx = isVertical ? 0.0 : 1.0;
      final dy = isVertical ? 1.0 : 0.0;
      var pos = 0.0;
      for (var i = 0; i < maxSegments && pos < total; i++) {
        final segEnd = (pos + dash).clamp(0.0, total);
        canvas.drawLine(
          Offset(sx + dx * pos, sy + dy * pos),
          Offset(sx + dx * segEnd, sy + dy * segEnd),
          paint,
        );
        pos += dash * 2; // dash + equal gap
      }
      return;
    }
    final paint = Paint()
      ..color = currentColor
      ..style = PaintingStyle.fill;
    if (pass == _PaintPass.halo) {
      // The halo band hugs the rule's silhouette uniformly: fill the rect
      // grown by half the halo width on every side.
      final grow = haloWidth / 2;
      canvas.drawRect(
        Rect.fromLTRB(left - grow, top - grow, right + grow, bottom + grow),
        Paint()..color = haloColor ?? currentColor,
      );
      return;
    }
    canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), paint);
  }

  // --- Horizontal layout (HBoxNode + Span children) -----------------------------

  void _paintHorizontal(
    Canvas canvas,
    List<BoxNode> children,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    var cursor = x;
    for (final child in children) {
      if (child is KernNode) {
        cursor += child.width * fontSize;
        continue;
      }
      _paintNode(canvas, child, cursor, baselineY, currentColor, pass);
      cursor += child.width * fontSize;
    }
  }

  // --- Span -----------------------------------------------------------------

  void _paintSpan(
    Canvas canvas,
    SpanNode node,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    final spanColor = _parseColor(node.color) ?? currentColor;
    _paintHorizontal(canvas, node.children, x, baselineY, spanColor, pass);
  }

  // --- VListNode ----------------------------------------------------------------

  void _paintVList(
    Canvas canvas,
    VListNode node,
    double x,
    double baselineY,
    Color currentColor,
    _PaintPass pass,
  ) {
    for (final pos in node.positions) {
      // `shift` is the downward offset of the element's baseline from the
      // vlist baseline (positive = down) → directly a +y in pixels. This
      // mirrors the SVG serializer exactly.
      final childBaselineY = baselineY + pos.shift * fontSize;
      _paintNode(canvas, pos.box, x, childBaselineY, currentColor, pass);
    }
  }

  // --- Color parsing --------------------------------------------------------

  /// Parses a CSS-ish color string ([str]) into a [Color], or `null` when it is
  /// absent/unparseable (so the caller falls back to the inherited color).
  ///
  /// Supports `#rgb`, `#rrggbb`, `#rrggbbaa`, and a small set of named colors.
  /// MVP: anything else returns `null`.
  static Color? _parseColor(String? str) {
    if (str == null) {
      return null;
    }
    final s = str.trim();
    if (s.isEmpty) {
      return null;
    }
    if (s.startsWith('#')) {
      return _parseHex(s.substring(1));
    }
    return _namedColors[s.toLowerCase()];
  }

  static Color? _parseHex(String hex) {
    int? parse(String h) => int.tryParse(h, radix: 16);
    switch (hex.length) {
      case 3:
        // #rgb → #rrggbb
        final r = parse(hex[0]);
        final g = parse(hex[1]);
        final b = parse(hex[2]);
        if (r == null || g == null || b == null) {
          return null;
        }
        return Color.fromARGB(0xFF, r * 17, g * 17, b * 17);
      case 4:
        return _parseHex(hex.split('').map((c) => '$c$c').join());
      case 6:
        final v = parse(hex);
        if (v == null) {
          return null;
        }
        return Color(0xFF000000 | v);
      case 8:
        final v = parse(hex);
        if (v == null) {
          return null;
        }
        // CSS #rrggbbaa → ARGB.
        final rgb = v >> 8;
        final a = v & 0xFF;
        return Color((a << 24) | rgb);
      default:
        return null;
    }
  }

  static const Map<String, Color> _namedColors = {
    // `\phantom`/`\vphantom`/`\hphantom` reserve their argument's dimensions
    // but must not paint it. The box tree carries that as the CSS keyword
    // `transparent` (Options.getColor), which the SVG backend emits verbatim.
    // Without an entry here _parseColor returns null and the span falls back to
    // the inherited color, painting the phantom body fully visible.
    'transparent': Color(0x00000000),
    // CSS colors from color-name (see LICENSE).
    'aliceblue': Color(0xFFF0F8FF),
    'antiquewhite': Color(0xFFFAEBD7),
    'aqua': Color(0xFF00FFFF),
    'aquamarine': Color(0xFF7FFFD4),
    'azure': Color(0xFFF0FFFF),
    'beige': Color(0xFFF5F5DC),
    'bisque': Color(0xFFFFE4C4),
    'black': Color(0xFF000000),
    'blanchedalmond': Color(0xFFFFEBCD),
    'blue': Color(0xFF0000FF),
    'blueviolet': Color(0xFF8A2BE2),
    'brown': Color(0xFFA52A2A),
    'burlywood': Color(0xFFDEB887),
    'cadetblue': Color(0xFF5F9EA0),
    'chartreuse': Color(0xFF7FFF00),
    'chocolate': Color(0xFFD2691E),
    'coral': Color(0xFFFF7F50),
    'cornflowerblue': Color(0xFF6495ED),
    'cornsilk': Color(0xFFFFF8DC),
    'crimson': Color(0xFFDC143C),
    'cyan': Color(0xFF00FFFF),
    'darkblue': Color(0xFF00008B),
    'darkcyan': Color(0xFF008B8B),
    'darkgoldenrod': Color(0xFFB8860B),
    'darkgray': Color(0xFFA9A9A9),
    'darkgreen': Color(0xFF006400),
    'darkgrey': Color(0xFFA9A9A9),
    'darkkhaki': Color(0xFFBDB76B),
    'darkmagenta': Color(0xFF8B008B),
    'darkolivegreen': Color(0xFF556B2F),
    'darkorange': Color(0xFFFF8C00),
    'darkorchid': Color(0xFF9932CC),
    'darkred': Color(0xFF8B0000),
    'darksalmon': Color(0xFFE9967A),
    'darkseagreen': Color(0xFF8FBC8F),
    'darkslateblue': Color(0xFF483D8B),
    'darkslategray': Color(0xFF2F4F4F),
    'darkslategrey': Color(0xFF2F4F4F),
    'darkturquoise': Color(0xFF00CED1),
    'darkviolet': Color(0xFF9400D3),
    'deeppink': Color(0xFFFF1493),
    'deepskyblue': Color(0xFF00BFFF),
    'dimgray': Color(0xFF696969),
    'dimgrey': Color(0xFF696969),
    'dodgerblue': Color(0xFF1E90FF),
    'firebrick': Color(0xFFB22222),
    'floralwhite': Color(0xFFFFFAF0),
    'forestgreen': Color(0xFF228B22),
    'fuchsia': Color(0xFFFF00FF),
    'gainsboro': Color(0xFFDCDCDC),
    'ghostwhite': Color(0xFFF8F8FF),
    'gold': Color(0xFFFFD700),
    'goldenrod': Color(0xFFDAA520),
    'gray': Color(0xFF808080),
    'green': Color(0xFF008000),
    'greenyellow': Color(0xFFADFF2F),
    'grey': Color(0xFF808080),
    'honeydew': Color(0xFFF0FFF0),
    'hotpink': Color(0xFFFF69B4),
    'indianred': Color(0xFFCD5C5C),
    'indigo': Color(0xFF4B0082),
    'ivory': Color(0xFFFFFFF0),
    'khaki': Color(0xFFF0E68C),
    'lavender': Color(0xFFE6E6FA),
    'lavenderblush': Color(0xFFFFF0F5),
    'lawngreen': Color(0xFF7CFC00),
    'lemonchiffon': Color(0xFFFFFACD),
    'lightblue': Color(0xFFADD8E6),
    'lightcoral': Color(0xFFF08080),
    'lightcyan': Color(0xFFE0FFFF),
    'lightgoldenrodyellow': Color(0xFFFAFAD2),
    'lightgray': Color(0xFFD3D3D3),
    'lightgreen': Color(0xFF90EE90),
    'lightgrey': Color(0xFFD3D3D3),
    'lightpink': Color(0xFFFFB6C1),
    'lightsalmon': Color(0xFFFFA07A),
    'lightseagreen': Color(0xFF20B2AA),
    'lightskyblue': Color(0xFF87CEFA),
    'lightslategray': Color(0xFF778899),
    'lightslategrey': Color(0xFF778899),
    'lightsteelblue': Color(0xFFB0C4DE),
    'lightyellow': Color(0xFFFFFFE0),
    'lime': Color(0xFF00FF00),
    'limegreen': Color(0xFF32CD32),
    'linen': Color(0xFFFAF0E6),
    'magenta': Color(0xFFFF00FF),
    'maroon': Color(0xFF800000),
    'mediumaquamarine': Color(0xFF66CDAA),
    'mediumblue': Color(0xFF0000CD),
    'mediumorchid': Color(0xFFBA55D3),
    'mediumpurple': Color(0xFF9370DB),
    'mediumseagreen': Color(0xFF3CB371),
    'mediumslateblue': Color(0xFF7B68EE),
    'mediumspringgreen': Color(0xFF00FA9A),
    'mediumturquoise': Color(0xFF48D1CC),
    'mediumvioletred': Color(0xFFC71585),
    'midnightblue': Color(0xFF191970),
    'mintcream': Color(0xFFF5FFFA),
    'mistyrose': Color(0xFFFFE4E1),
    'moccasin': Color(0xFFFFE4B5),
    'navajowhite': Color(0xFFFFDEAD),
    'navy': Color(0xFF000080),
    'oldlace': Color(0xFFFDF5E6),
    'olive': Color(0xFF808000),
    'olivedrab': Color(0xFF6B8E23),
    'orange': Color(0xFFFFA500),
    'orangered': Color(0xFFFF4500),
    'orchid': Color(0xFFDA70D6),
    'palegoldenrod': Color(0xFFEEE8AA),
    'palegreen': Color(0xFF98FB98),
    'paleturquoise': Color(0xFFAFEEEE),
    'palevioletred': Color(0xFFDB7093),
    'papayawhip': Color(0xFFFFEFD5),
    'peachpuff': Color(0xFFFFDAB9),
    'peru': Color(0xFFCD853F),
    'pink': Color(0xFFFFC0CB),
    'plum': Color(0xFFDDA0DD),
    'powderblue': Color(0xFFB0E0E6),
    'purple': Color(0xFF800080),
    'rebeccapurple': Color(0xFF663399),
    'red': Color(0xFFFF0000),
    'rosybrown': Color(0xFFBC8F8F),
    'royalblue': Color(0xFF4169E1),
    'saddlebrown': Color(0xFF8B4513),
    'salmon': Color(0xFFFA8072),
    'sandybrown': Color(0xFFF4A460),
    'seagreen': Color(0xFF2E8B57),
    'seashell': Color(0xFFFFF5EE),
    'sienna': Color(0xFFA0522D),
    'silver': Color(0xFFC0C0C0),
    'skyblue': Color(0xFF87CEEB),
    'slateblue': Color(0xFF6A5ACD),
    'slategray': Color(0xFF708090),
    'slategrey': Color(0xFF708090),
    'snow': Color(0xFFFFFAFA),
    'springgreen': Color(0xFF00FF7F),
    'steelblue': Color(0xFF4682B4),
    'tan': Color(0xFFD2B48C),
    'teal': Color(0xFF008080),
    'thistle': Color(0xFFD8BFD8),
    'tomato': Color(0xFFFF6347),
    'turquoise': Color(0xFF40E0D0),
    'violet': Color(0xFFEE82EE),
    'wheat': Color(0xFFF5DEB3),
    'white': Color(0xFFFFFFFF),
    'whitesmoke': Color(0xFFF5F5F5),
    'yellow': Color(0xFFFFFF00),
    'yellowgreen': Color(0xFF9ACD32),
  };

  @override
  bool shouldRepaint(covariant KatexBoxPainter oldDelegate) {
    return !identical(oldDelegate.root, root) ||
        oldDelegate.fontSize != fontSize ||
        oldDelegate.color != color ||
        oldDelegate.inkPadEm != inkPadEm ||
        oldDelegate.animationMode != animationMode ||
        oldDelegate.haloColor != haloColor ||
        oldDelegate.haloWidth != haloWidth ||
        !listEquals(oldDelegate.fontFamilyFallback, fontFamilyFallback) ||
        !identical(oldDelegate.progress, progress);
  }
}

/// A single deferred leaf draw used by the per-element reveal animation.
///
/// Captures everything needed to paint one leaf later, in a chosen order and
/// at a chosen opacity: its [left] edge (the ordering key), a [bounds] box for
/// the per-element fade layer, the [draw] closure that paints it, and the
/// [revealStart] (0 → 1) assigned by `_assignReveal`.
class _LeafOp {
  _LeafOp({required this.left, required this.bounds, required this.draw});

  /// The leaf's left edge in px — the key the directional reveal orders by.
  final double left;

  /// The leaf's bounding box in px (grown by the ink-overflow pad), used to
  /// bound the per-element alpha layer.
  final Rect bounds;

  /// Paints the leaf onto the given canvas (at its resolved position/colour).
  final void Function(Canvas canvas) draw;

  /// This leaf's integer reveal rank (held as a double), set in
  /// `_assignReveal`. The element reveals during the `[rank/N, (rank + 1)/N]`
  /// slice of the timeline.
  double revealStart = 0;
}

/// Cache key for a laid-out glyph [TextPainter].
@immutable
class _GlyphKey {
  const _GlyphKey({
    required this.text,
    required this.family,
    required this.variant,
    required this.sizePx,
    required this.colorValue,
  });

  final String text;
  final String family;
  final KatexFontVariant variant;
  final double sizePx;
  final int colorValue;

  @override
  bool operator ==(Object other) =>
      other is _GlyphKey &&
      other.text == text &&
      other.family == family &&
      other.variant == variant &&
      other.sizePx == sizePx &&
      other.colorValue == colorValue;

  @override
  int get hashCode => Object.hash(text, family, variant, sizePx, colorValue);
}

/// Parses an SVG path `d` string into a [Path].
///
/// Supports the full SVG path command set that appears in KaTeX's
/// `svgGeometry` data: move (`M`/`m`), line (`L`/`l`, `H`/`h`, `V`/`v`), cubic
/// Bézier (`C`/`c`, `S`/`s`), quadratic Bézier (`Q`/`q`, `T`/`t`), elliptical
/// arc (`A`/`a`), and close (`Z`/`z`), in both absolute (uppercase) and
/// relative (lowercase) forms, including the SVG implicit-repeat rule (extra
/// coordinate sets after a command repeat it; extras after `M`/`m` are treated
/// as `L`/`l`). Numbers may be separated by whitespace and/or commas, may omit
/// the leading `0` (`.5`), and may pack a sign as a separator (`1-2`).
///
/// Exposed (non-private) so it can be unit-tested directly.
Path parseSvgPath(String d) {
  return _SvgPathParser(d).parse();
}

class _SvgPathParser {
  _SvgPathParser(this._d);

  final String _d;
  int _pos = 0;

  final Path _path = Path();

  // Current point.
  double _cx = 0;
  double _cy = 0;
  // Subpath start (for Z).
  double _sx = 0;
  double _sy = 0;
  // Last control point of the previous cubic/quadratic, for S/T smoothing.
  double? _lastCubicCx;
  double? _lastCubicCy;
  double? _lastQuadCx;
  double? _lastQuadCy;

  Path parse() {
    String? cmd;
    while (true) {
      _skipSep();
      if (_pos >= _d.length) {
        break;
      }
      final ch = _d[_pos];
      if (_isCommand(ch)) {
        cmd = ch;
        _pos++;
      } else if (cmd == null) {
        // Malformed: bail gracefully with whatever we have.
        break;
      }
      _runCommand(cmd);
      // After M/m the implicit repeat is L/l.
      if (cmd == 'M') {
        cmd = 'L';
      } else if (cmd == 'm') {
        cmd = 'l';
      }
    }
    return _path;
  }

  void _runCommand(String cmd) {
    switch (cmd) {
      case 'M':
        final x = _num();
        final y = _num();
        _cx = x;
        _cy = y;
        _path.moveTo(_cx, _cy);
        _sx = _cx;
        _sy = _cy;
        _resetSmooth();
      case 'm':
        final x = _num();
        final y = _num();
        _cx += x;
        _cy += y;
        _path.moveTo(_cx, _cy);
        _sx = _cx;
        _sy = _cy;
        _resetSmooth();
      case 'L':
        final x = _num();
        final y = _num();
        _cx = x;
        _cy = y;
        _path.lineTo(_cx, _cy);
        _resetSmooth();
      case 'l':
        _cx += _num();
        _cy += _num();
        _path.lineTo(_cx, _cy);
        _resetSmooth();
      case 'H':
        _cx = _num();
        _path.lineTo(_cx, _cy);
        _resetSmooth();
      case 'h':
        _cx += _num();
        _path.lineTo(_cx, _cy);
        _resetSmooth();
      case 'V':
        _cy = _num();
        _path.lineTo(_cx, _cy);
        _resetSmooth();
      case 'v':
        _cy += _num();
        _path.lineTo(_cx, _cy);
        _resetSmooth();
      case 'C':
        _cubic(_num(), _num(), _num(), _num(), _num(), _num());
      case 'c':
        _cubic(
          _cx + _num(),
          _cy + _num(),
          _cx + _num(),
          _cy + _num(),
          _cx + _num(),
          _cy + _num(),
        );
      case 'S':
        final c1 = _reflectedCubic();
        _cubic(c1.dx, c1.dy, _num(), _num(), _num(), _num());
      case 's':
        final c1 = _reflectedCubic();
        _cubic(
          c1.dx,
          c1.dy,
          _cx + _num(),
          _cy + _num(),
          _cx + _num(),
          _cy + _num(),
        );
      case 'Q':
        _quad(_num(), _num(), _num(), _num());
      case 'q':
        _quad(_cx + _num(), _cy + _num(), _cx + _num(), _cy + _num());
      case 'T':
        final c = _reflectedQuad();
        _quad(c.dx, c.dy, _num(), _num());
      case 't':
        final c = _reflectedQuad();
        _quad(c.dx, c.dy, _cx + _num(), _cy + _num());
      case 'A':
        _arc(_num(), _num(), _num(), _num(), _num(), _num(), _num());
      case 'a':
        _arc(
          _num(),
          _num(),
          _num(),
          _num(),
          _num(),
          _cx + _num(),
          _cy + _num(),
        );
      case 'Z':
      case 'z':
        _path.close();
        _cx = _sx;
        _cy = _sy;
        _resetSmooth();
      default:
        // Unknown command: skip one number to avoid an infinite loop.
        if (_hasNumber()) {
          _num();
        }
    }
  }

  void _cubic(double x1, double y1, double x2, double y2, double x, double y) {
    _path.cubicTo(x1, y1, x2, y2, x, y);
    _cx = x;
    _cy = y;
    _lastCubicCx = x2;
    _lastCubicCy = y2;
    _lastQuadCx = null;
    _lastQuadCy = null;
  }

  void _quad(double x1, double y1, double x, double y) {
    _path.quadraticBezierTo(x1, y1, x, y);
    _cx = x;
    _cy = y;
    _lastQuadCx = x1;
    _lastQuadCy = y1;
    _lastCubicCx = null;
    _lastCubicCy = null;
  }

  Offset _reflectedCubic() {
    if (_lastCubicCx != null) {
      return Offset(2 * _cx - _lastCubicCx!, 2 * _cy - _lastCubicCy!);
    }
    return Offset(_cx, _cy);
  }

  Offset _reflectedQuad() {
    if (_lastQuadCx != null) {
      return Offset(2 * _cx - _lastQuadCx!, 2 * _cy - _lastQuadCy!);
    }
    return Offset(_cx, _cy);
  }

  void _arc(
    double rx,
    double ry,
    double xAxisRotation,
    double largeArc,
    double sweep,
    double x,
    double y,
  ) {
    _path.arcToPoint(
      Offset(x, y),
      radius: Radius.elliptical(rx, ry),
      rotation: xAxisRotation,
      largeArc: largeArc != 0,
      clockwise: sweep != 0,
    );
    _cx = x;
    _cy = y;
    _resetSmooth();
  }

  void _resetSmooth() {
    _lastCubicCx = null;
    _lastCubicCy = null;
    _lastQuadCx = null;
    _lastQuadCy = null;
  }

  // --- Tokenizer ------------------------------------------------------------

  static bool _isCommand(String c) => 'MmLlHhVvCcSsQqTtAaZz'.contains(c);

  void _skipSep() {
    while (_pos < _d.length) {
      final c = _d.codeUnitAt(_pos);
      // space, tab, CR, LF, comma
      if (c == 0x20 || c == 0x09 || c == 0x0d || c == 0x0a || c == 0x2c) {
        _pos++;
      } else {
        break;
      }
    }
  }

  bool _hasNumber() {
    _skipSep();
    if (_pos >= _d.length) {
      return false;
    }
    final c = _d[_pos];
    return (c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39) ||
        c == '-' ||
        c == '+' ||
        c == '.';
  }

  double _num() {
    _skipSep();
    final start = _pos;
    var seenDot = false;
    var seenExp = false;
    if (_pos < _d.length && (_d[_pos] == '-' || _d[_pos] == '+')) {
      _pos++;
    }
    while (_pos < _d.length) {
      final c = _d[_pos];
      final code = c.codeUnitAt(0);
      if (code >= 0x30 && code <= 0x39) {
        _pos++;
      } else if (c == '.' && !seenDot && !seenExp) {
        seenDot = true;
        _pos++;
      } else if ((c == 'e' || c == 'E') && !seenExp) {
        seenExp = true;
        _pos++;
        if (_pos < _d.length && (_d[_pos] == '-' || _d[_pos] == '+')) {
          _pos++;
        }
      } else {
        break;
      }
    }
    if (_pos == start) {
      // No number where one was expected; consume one char to make progress.
      _pos++;
      return 0;
    }
    return double.tryParse(_d.substring(start, _pos)) ?? 0;
  }
}

/// Which of the two passes a leaf painter is drawing.
///
/// The halo pass strokes every leaf in [KatexBoxPainter.haloColor]; the fill
/// pass then paints the normal glyphs over it.
enum _PaintPass { fill, halo }
