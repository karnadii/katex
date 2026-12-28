/// The public [Math] widget — the user-facing entry point for rendering LaTeX
/// math in Flutter (T-017, milestone 5).
///
/// [Math] is a thin, declarative wrapper over the pure-Dart pipeline: it asks
/// a [MathBoxCache] for the backend-agnostic box tree (parsing and building it
/// only when the formula or options changed), then paints that tree with the
/// T-016 [KatexBoxPainter] inside a correctly-sized [CustomPaint]. There is no
/// re-parsing during paint — the widget is a pure consumer of the box tree, in
/// keeping with `PLAN.md`.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_katex/src/math_box_cache.dart';
import 'package:flutter_katex/src/render/box_painter.dart';
import 'package:flutter_katex/src/render/text_run_painter.dart' show watchFontChanges;
import 'package:katex_layout/katex_layout.dart';

/// The default base font size, in logical pixels per em, used when the caller
/// does not pass [Math.fontSize].
///
/// KaTeX's box tree is laid out in **em** units; the painter multiplies those
/// by a pixels-per-em value to get logical pixels. 20.0 px/em is a readable
/// default roughly matching a typical body text size.
const double kDefaultMathFontSize = 20;

/// A widget that renders a LaTeX math [tex] string.
///
/// Example:
/// ```dart
/// Math(r'\frac{a}{b}')
/// Math(r'\sum_{i=0}^{n} i', displayMode: true, fontSize: 28, color: Colors.indigo)
/// ```
///
/// ## Sizing & `fontSize` semantics
/// [fontSize] is the **base size in logical pixels per em** that the box tree
/// is scaled by (it is *not* multiplied by [KatexOptions.fontSize] — this
/// widget owns the px-per-em mapping directly). When omitted it defaults to
/// [kDefaultMathFontSize] (20.0). The widget sizes itself to the intrinsic
/// extent of the rendered box (`boxSizePx`), so it lays out correctly inside
/// rows, columns, wraps, etc.
///
/// ## Line breaking
/// By default a long expression is laid out on a single line and overflows its
/// parent, which is KaTeX's own behaviour. Pass [softWrap] to wrap it instead:
/// the expression is broken onto as many lines as the incoming constraints
/// need, at TeX's break opportunities only — after a top-level binary operator
/// (`+`, `-`, `\times`, …), a top-level relation (`=`, `<`, …), or an explicit
/// `\allowbreak`. Nothing inside `{...}`, a fraction, or a `\left…\right` pair
/// is ever broken, so a single wide `\frac` still overflows: there is nowhere
/// legal to cut it.
///
/// ```dart
/// Math(r'a + b + c = d + e + f + g + h', softWrap: true)   // wraps to parent
/// Math(r'a + b + c = d', maxWidth: 200)                    // wraps at 200px
/// ```
///
/// [maxWidth] sets an explicit budget in logical pixels and takes precedence
/// over [softWrap]. Under an unbounded width constraint (a horizontal
/// [ListView], an unconstrained [Row]) [softWrap] has nothing to wrap to and
/// the expression stays on one line.
///
/// ## Error handling
/// [renderToBox] may throw a [ParseError] on invalid input. Behaviour:
///  * If [throwOnError] is `true`, the error propagates out of [build] (the
///    caller is responsible for catching it).
///  * Otherwise, if [onError] is provided, its result is rendered in place of
///    the math.
///  * Otherwise (the default), a non-fatal fallback is shown: the raw [tex] in
///    KaTeX's error red (`#cc0000`). The widget tree never crashes.
class Math extends StatelessWidget {
  /// Creates a [Math] widget for the LaTeX source [tex].
  const Math(
    this.tex, {
    super.key,
    this.displayMode = false,
    this.fontSize,
    this.color,
    this.onError,
    this.throwOnError = false,
    this.softWrap = false,
    this.maxWidth,
    this.minShrinkScale,
    this.haloColor,
    this.haloWidth = 3.0,
    this.cache,
  }) : assert(
         minShrinkScale == null || (minShrinkScale > 0 && minShrinkScale <= 1),
         'minShrinkScale must be in (0, 1]',
       );

  /// The LaTeX math source to render (e.g. `r'\frac{a}{b}'`).
  final String tex;

  /// Whether to typeset as display math (`true`) or inline math (`false`, the
  /// default), mirroring KaTeX's `displayMode`.
  final bool displayMode;

  /// Base size in **logical pixels per em**. Defaults to
  /// [kDefaultMathFontSize] when `null`.
  final double? fontSize;

  /// The base text color. When `null`, the ambient [DefaultTextStyle] color is
  /// used (falling back to opaque black). Colors set *inside* the expression
  /// (e.g. `\textcolor`) still override this for their sub-trees.
  final Color? color;

  /// Builder invoked to render a fallback when parsing/building throws and
  /// [throwOnError] is `false`. When `null`, a default red-[tex] fallback is
  /// shown instead.
  final Widget Function(BuildContext context, Object error)? onError;

  /// Whether to rethrow a parse/build error out of [build] (`false` by
  /// default). When `false`, errors are handled via [onError] or the default
  /// fallback and never crash the widget tree.
  final bool throwOnError;

  /// Whether to wrap a long expression onto several lines to fit the incoming
  /// width constraint (`false` by default — KaTeX's own single-line
  /// behaviour). See "Line breaking" above. Ignored when [maxWidth] is set.
  final bool softWrap;

  /// An explicit line-breaking budget in **logical pixels**, or `null` to use
  /// the incoming constraint (when [softWrap]) / not wrap at all.
  final double? maxWidth;

  /// When a formula is still wider than its budget after wrapping, the
  /// smallest uniform scale it may be shrunk to in order to fit, or `null`
  /// (the default) to never shrink.
  ///
  /// Below this scale the glyphs stop being legible, so the formula keeps its
  /// natural width and overflows instead; the host is expected to scroll it.
  /// Only applies when a width budget exists ([maxWidth], or [softWrap] under
  /// a bounded constraint).
  final double? minShrinkScale;

  /// Optional contrasting colour stroked behind every glyph, so a label stays
  /// readable where it crosses a curve or grid line. `null` skips the pass.
  final Color? haloColor;

  /// Halo stroke width in logical pixels. Ignored when [haloColor] is `null`.
  final double haloWidth;

  /// Where laid-out box trees are kept between builds. Defaults to
  /// [MathBoxCache.shared]; pass your own to bound the cache to a scope.
  final MathBoxCache? cache;

  /// KaTeX's error color (`#cc0000`), used for the default fallback rendering.
  static const Color _errorColor = Color(0xFFCC0000);

  @override
  Widget build(BuildContext context) {
    // Text runs are measured with the platform's fonts.
    watchFontChanges();
    return ListenableBuilder(
      listenable: PaintingBinding.instance.systemFonts,
      builder: (context, _) => _buildForBudget(context),
    );
  }

  Widget _buildForBudget(BuildContext context) {
    if (maxWidth != null) {
      return _buildMath(context, maxWidth);
    }
    if (!softWrap) {
      return _buildMath(context, null);
    }
    // Wrapping needs the incoming width, which is only known at layout time.
    return LayoutBuilder(
      builder: (context, constraints) =>
          _buildMath(context, constraints.maxWidth),
    );
  }

  /// Converts a pixel budget to the em budget `katex_layout` breaks lines on.
  ///
  /// The painted canvas is [boxSizePxPadded] — the box grown by
  /// [kInkOverflowPadEm] on each side — so the box itself may only use what is
  /// left after that pad. A non-finite or degenerate (≤ 0) budget disables
  /// wrapping rather than putting every chunk on its own line.
  static double? _emBudget(double? widthPx, double fontSizePx) {
    if (widthPx == null || !widthPx.isFinite || fontSizePx <= 0) {
      return null;
    }
    final em = widthPx / fontSizePx - 2 * kInkOverflowPadEm;
    return em > 0 ? em : null;
  }

  Widget _buildMath(BuildContext context, double? requestedBudgetPx) {
    // A non-finite or non-positive budget means "no budget", for wrapping and
    // shrinking alike.
    final budgetPx =
        requestedBudgetPx != null &&
            requestedBudgetPx.isFinite &&
            requestedBudgetPx > 0
        ? requestedBudgetPx
        : null;
    final baseColor =
        color ??
        DefaultTextStyle.of(context).style.color ??
        const Color(0xFF000000);
    final fontSizePx = fontSize ?? kDefaultMathFontSize;

    final BoxNode box;
    try {
      // The tree is colour-neutral: the base colour is applied at paint time,
      // so recolouring a formula is a cache hit and costs no re-layout.
      box = (cache ?? MathBoxCache.shared).resolve(
        tex,
        flutterKatexOptions(
          displayMode: displayMode,
          throwOnError: throwOnError,
          maxWidthEm: _emBudget(budgetPx, fontSizePx),
        ),
      );
    } on Object catch (error) {
      if (throwOnError) {
        rethrow;
      }
      return _buildError(context, error);
    }

    // Size to the box PLUS an ink-overflow pad on every side, and paint with
    // the matching origin offset, so glyph/SVG ink that overflows the metric
    // box (bold-glyph overshoot, brace SVG, deep \cfrac denominators) is not
    // clipped by a parent. Mirrors the SVG serializer's content pad.
    final size = boxSizePxPadded(box, fontSizePx);
    final canvas = SizedBox.fromSize(
      size: size,
      child: CustomPaint(
        size: size,
        painter: KatexBoxPainter(
          box,
          fontSize: fontSizePx,
          color: baseColor,
          inkPadEm: kInkOverflowPadEm,
          haloColor: haloColor,
          haloWidth: haloWidth,
        ),
      ),
    );

    return Semantics(label: tex, child: _shrinkToFit(canvas, size, budgetPx));
  }

  /// Scales [canvas] down to [budgetPx] when it is too wide and the scale
  /// stays at or above [minShrinkScale]; otherwise returns it untouched.
  Widget _shrinkToFit(Widget canvas, Size size, double? budgetPx) {
    final floor = minShrinkScale;
    if (floor == null || budgetPx == null) {
      return canvas;
    }
    final scale = size.width > 0 ? math.min(1.0, budgetPx / size.width) : 1.0;
    if (scale >= 1.0 || scale < floor) {
      return canvas;
    }
    // FittedBox lays the canvas out at its natural size and scales the paint,
    // so the pivot is the canvas's own top-left rather than a clamped box.
    return SizedBox(
      width: size.width * scale,
      height: size.height * scale,
      child: FittedBox(alignment: Alignment.topLeft, child: canvas),
    );
  }

  Widget _buildError(BuildContext context, Object error) {
    if (onError != null) {
      return onError!(context, error);
    }
    return Text(tex, style: const TextStyle(color: _errorColor));
  }
}
