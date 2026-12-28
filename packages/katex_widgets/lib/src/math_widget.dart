import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:katex_widgets/src/math_box_cache.dart';
import 'package:katex_widgets/src/math_error.dart';
import 'package:katex_widgets/src/math_view.dart';
import 'package:katex_layout/katex_layout.dart';

/// Shows a LaTeX formula.
///
/// ```dart
/// Math(r'\frac{a}{b}')
/// Math(r'\sum_{i=0}^{n} i', displayMode: true, fontSize: 28)
/// Math(r'a + b = c + d', softWrap: true)
/// Math(r'x \in \R', options: KatexOptions(macros: {r'\R': r'\mathbb{R}'}))
/// ```
///
/// It takes its size and colour from the surrounding [DefaultTextStyle] and
/// follows the text size setting of the user, like [Text]. Letters of scripts
/// the KaTeX fonts lack come from the `fontFamilyFallback` of that style, then
/// from the platform.
///
/// The widget is as large as the formula. It reports a baseline, so it lines up
/// with text in a [Row] that aligns on it. Use `mathSpan` inside a paragraph.
class Math extends StatelessWidget {
  /// Shows the formula [tex].
  const Math(
    this.tex, {
    super.key,
    this.displayMode = false,
    this.fontSize,
    this.color,
    this.options,
    this.softWrap = false,
    this.maxWidth,
    this.minShrinkScale,
    this.haloColor,
    this.haloWidth = 3,
    this.textScaler,
    this.throwOnError = false,
    this.onError,
    this.cache,
  }) : assert(
         minShrinkScale == null || (minShrinkScale > 0 && minShrinkScale <= 1),
         'minShrinkScale must be in (0, 1]',
       );

  /// The LaTeX source, for example `r'\frac{a}{b}'`.
  final String tex;

  /// Whether to typeset as display math, on a line of its own, instead of as
  /// inline math.
  final bool displayMode;

  /// The size of the formula in logical pixels per em, before [textScaler].
  ///
  /// Defaults to the font size of the surrounding [DefaultTextStyle].
  final double? fontSize;

  /// The colour of everything the formula gives no colour of its own.
  ///
  /// Defaults to the colour of the surrounding [DefaultTextStyle].
  final Color? color;

  /// Your macros, [KatexOptions.trust] and the other options of KaTeX.
  ///
  /// Its `displayMode`, `fontSize`, `throwOnError` and `maxWidth` are not used:
  /// the widget has its own.
  final KatexOptions? options;

  /// Whether to wrap a formula that is wider than the widget may be.
  ///
  /// It is broken after a top-level operator (`+`, `\times`), after a top-level
  /// relation (`=`, `<`) or at `\allowbreak`, and nowhere else: a wide fraction
  /// overflows. Has no effect where the width is unbounded, as in a [Row].
  final bool softWrap;

  /// The width in logical pixels to wrap at, instead of the one the parent
  /// allows. Wraps also without [softWrap].
  final double? maxWidth;

  /// How far a formula that is still too wide after wrapping may shrink, as a
  /// fraction of its size. `null` never shrinks it.
  ///
  /// If it would have to be smaller than this, it keeps its size and overflows,
  /// so you can let the user scroll. Needs a width to fit: [maxWidth], or
  /// [softWrap] where the width is bounded.
  final double? minShrinkScale;

  /// The colour of an outline behind the formula, which keeps it readable on
  /// top of a picture or a curve. `null` draws none.
  final Color? haloColor;

  /// The width of the outline in logical pixels.
  final double haloWidth;

  /// How the text size setting of the user changes [fontSize].
  ///
  /// Defaults to that of the surrounding [MediaQuery], as for [Text].
  final TextScaler? textScaler;

  /// Whether to throw while building if [tex] is not valid.
  ///
  /// Without it, source that cannot be parsed is shown by [onError], and an
  /// unknown command is red among the rest of the formula.
  final bool throwOnError;

  /// Builds what to show instead of source that cannot be parsed.
  ///
  /// Defaults to the source itself, in red.
  final MathErrorBuilder? onError;

  /// Where the layout is kept. Defaults to [MathBoxCache.shared].
  final MathBoxCache? cache;

  @override
  Widget build(BuildContext context) => MathView(
    tex,
    displayMode: displayMode,
    fontSize: fontSize,
    color: color,
    options: options,
    softWrap: softWrap,
    maxWidth: maxWidth,
    minShrinkScale: minShrinkScale,
    haloColor: haloColor,
    haloWidth: haloWidth,
    textScaler: textScaler,
    throwOnError: throwOnError,
    onError: onError,
    cache: cache,
  );

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(StringProperty('tex', tex));
  }
}
