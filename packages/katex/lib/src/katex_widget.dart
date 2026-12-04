/// The public `KaTeXWidget` — the user-facing entry point for rendering LaTeX
/// math with KaTeX.
///
/// This widget is the **drop-in twin** of `ratex_flutter`'s `RaTeXWidget`:
/// same constructor parameter names, same defaults, same error contract, same
/// semantics. Code that renders a formula with RaTeX can swap the widget name
/// and the import and keep working:
///
/// ```dart
/// // RaTeX
/// RaTeXWidget(latex: r'\frac{a}{b}', fontSize: 20, color: Colors.black)
///
/// // KaTeX
/// KaTeXWidget(latex: r'\frac{a}{b}', fontSize: 20, color: Colors.black)
/// ```
///
/// The differences worth knowing about:
///
///  * **Where the work happens.** RaTeX is native (FFI) and renders through
///    an isolate hop; KaTeX here is pure Dart and renders on the calling
///    isolate. A KaTeX formula therefore appears in its first frame, with no
///    loading placeholder.
///
///  * **What a width budget does.** Both engines *wrap* a long formula at
///    TeX's break opportunities, then scale it down to fit — but only to
///    0.75× natural size. Below that the glyphs stop being legible, so the
///    formula keeps its natural width and the host is expected to scroll it.
///    This is the behaviour `LatexHorizontalScroll` in mathnote relies on.
library;

import 'package:flutter/widgets.dart';

import 'katex_engine.dart';
import 'katex_exception.dart';
import 'math_widget.dart';

/// The smallest scale a formula may be shrunk to before it is left at its
/// natural size and allowed to overflow.
///
/// Matches `RaTeXWidget`: below 0.75× the glyphs stop being legible, so the
/// engine gives up and returns the natural width — the host then scrolls it
/// rather than showing unreadable maths.
const double kMinScale = 0.75;

/// A widget that renders a LaTeX math [latex] string with KaTeX.
///
/// Example:
/// ```dart
/// KaTeXWidget(latex: r'\sum_{i=0}^{n} i', displayMode: true, fontSize: 28)
/// ```
class KaTeXWidget extends StatefulWidget {
  /// Creates a widget that renders [latex].
  const KaTeXWidget({
    super.key,
    required this.latex,
    this.fontSize = 24,
    this.displayMode = true,
    this.color,
    this.maxWidth,
    this.haloColor,
    this.haloWidth = 3.0,
    this.onError,
  });

  /// The LaTeX math source to render (e.g. `r'\frac{a}{b}'`).
  final String latex;

  /// Base size in **logical pixels per em**.
  final double fontSize;

  /// Whether to typeset as display math (`true`) or inline math (`false`),
  /// mirroring KaTeX's `displayMode` and RaTeX's `displayMode`.
  final bool displayMode;

  /// The base text colour. When `null`, the ambient [DefaultTextStyle] colour
  /// is used (falling back to opaque black). Colours set *inside* the
  /// expression (e.g. `\textcolor`) still override this for their sub-tree.
  final Color? color;

  /// Available width in logical pixels.
  ///
  /// A formula wider than this is **wrapped** onto several lines at TeX's
  /// break opportunities, then scaled down to fit — but only down to
  /// [kMinScale]. Below that it keeps its natural width and overflows, which
  /// the host is expected to scroll.
  final double? maxWidth;

  /// Optional contrasting colour drawn as a glyph-level stroke behind every
  /// item in the formula. Pass the plot's background colour so the label
  /// stays readable when it crosses a curve, grid line, or axis. Set `null`
  /// (default) to skip the halo pass.
  final Color? haloColor;

  /// Halo stroke width in logical pixels. Ignored when [haloColor] is `null`.
  /// Defaults to `3.0` (matches RaTeX and the plotter's `paintTextWithHalo`).
  final double haloWidth;

  /// Called when the formula cannot be parsed. The widget then falls back to
  /// a red error label rather than throwing.
  final void Function(KaTeXException)? onError;

  @override
  State<KaTeXWidget> createState() => _KaTeXWidgetState();
}

class _KaTeXWidgetState extends State<KaTeXWidget> {
  /// The formula whose error was last delivered, so one failing formula
  /// notifies the host once rather than on every rebuild.
  (String, bool)? _reported;

  @override
  Widget build(BuildContext context) {
    return Math(
      widget.latex,
      displayMode: widget.displayMode,
      fontSize: widget.fontSize,
      color: widget.color,
      maxWidth: widget.maxWidth,
      minShrinkScale: kMinScale,
      haloColor: widget.haloColor,
      haloWidth: widget.haloWidth,
      onError: _buildError,
    );
  }

  Widget _buildError(BuildContext context, Object error) {
    final exception = coerceRenderError(error);
    _reportOnce(exception);
    return Text(
      'KaTeX error: ${exception.message}',
      style: const TextStyle(color: Color(0xFFCC0000), fontSize: 12),
    );
  }

  /// Delivers the failure to [KaTeXWidget.onError] *after* the current build.
  ///
  /// The formula is laid out inside a build, and a host's error handler
  /// typically calls `setState` (to fall back to raw text), which is illegal
  /// mid-build. The widget's own fallback still renders immediately.
  void _reportOnce(KaTeXException error) {
    final onError = widget.onError;
    final key = (widget.latex, widget.displayMode);
    if (onError == null || _reported == key) return;
    _reported = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A post-frame callback cannot be cancelled, so a formula replaced
      // between the failure and the delivery must not report a stale error.
      if (!mounted || _reported != (widget.latex, widget.displayMode)) return;
      onError(error);
    });
  }
}
