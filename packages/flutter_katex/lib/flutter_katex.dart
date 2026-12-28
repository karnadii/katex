/// Flutter widgets that render LaTeX math by painting the box tree produced by
/// the pure-Dart `katex_layout` package.
///
///  * [Math] — a widget, with optional soft wrapping, shrink-to-fit and a halo.
///  * [AnimatedMath] — the same, revealed over time.
///  * [mathSpan] — math inline in a [Text.rich] paragraph.
///  * [MathBoxCache] — the injectable cache of laid-out box trees.
///  * [KatexBoxPainter] — the painter, for hosts that draw a box tree
///    themselves.
///
/// See `PLAN.md` and `tickets/BOARD.md` at the repo root for status.
library;

export 'src/animated_math_widget.dart';
export 'src/font_mapping.dart';
export 'src/math_box_cache.dart';
export 'src/math_span.dart' show mathSpan;
export 'src/math_widget.dart';
export 'src/render/box_painter.dart';
export 'src/render/text_run_painter.dart' hide fontChanges, watchFontChanges;
