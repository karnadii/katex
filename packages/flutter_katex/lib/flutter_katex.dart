/// LaTeX math for Flutter, drawn with KaTeX's layout and fonts.
///
///  * [Math] shows a formula.
///  * [AnimatedMath] shows one piece by piece.
///  * [mathSpan] puts one inside a paragraph.
///  * [KatexBoxPainter] paints one on a canvas of your own.
///
/// The parsing and layout are in the pure-Dart package `katex_layout`. The types
/// of it that you need here are exported from this library too.
library;

export 'package:katex_layout/katex_layout.dart'
    show
        BoxNode,
        KatexFont,
        KatexFontFamily,
        KatexFontVariant,
        KatexOptions,
        KatexStrict,
        KatexStrictDetails,
        KatexTrust,
        KatexTrustRequest,
        ParseError,
        SourceLocation,
        StyledTextRunMeasurer,
        TextRunMeasurer,
        TextRunMetrics;

export 'src/animated_math_widget.dart' show AnimatedMath;
export 'src/math_box_cache.dart' show MathBoxCache;
export 'src/math_error.dart' show MathErrorBuilder, MathErrorDetails;
export 'src/math_span.dart' show mathSpan;
export 'src/math_widget.dart' show Math;
export 'src/render/box_painter.dart'
    show KatexBoxPainter, MathAnimationMode, kInkOverflowPadEm;
export 'src/render/text_run_painter.dart' show flutterTextRunMeasurer;
