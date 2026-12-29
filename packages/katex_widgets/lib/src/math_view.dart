import 'package:flutter/widgets.dart';
import 'package:katex_widgets/src/math_box_cache.dart';
import 'package:katex_widgets/src/math_error.dart';
import 'package:katex_widgets/src/render/box_painter.dart';
import 'package:katex_widgets/src/render/render_math.dart';
import 'package:katex_widgets/src/render/text_run_painter.dart'
    show watchFontChanges;
import 'package:katex_layout/katex_layout.dart';

/// KaTeX's colour for input it does not understand.
const Color _errorColor = Color(0xFFCC0000);

/// A formula together with everything its layout depends on.
class MathSource {
  /// The formula [tex] at the place of [context], which decides the fonts for
  /// other scripts.
  MathSource.of(
    BuildContext context,
    this._tex, {
    required bool displayMode,
    required bool throwOnError,
    required KatexOptions? options,
    required MathBoxCache? cache,
  }) : _cache = cache ?? MathBoxCache.shared,
       fontFamilyFallback =
           DefaultTextStyle.of(context).style.fontFamilyFallback ?? const [],
       _options = (options ?? const KatexOptions()).copyWith(
         displayMode: displayMode,
         throwOnError: throwOnError,
         maxWidth: double.infinity,
       );

  final String _tex;
  final KatexOptions _options;
  final MathBoxCache _cache;

  /// The fonts to try first for text the KaTeX fonts have no glyphs for.
  final List<String> fontFamilyFallback;

  /// The formula within [maxWidthEm]. Throws if it cannot be rendered.
  BoxNode layOut([double maxWidthEm = double.infinity]) =>
      _cache.resolveOrThrow(
        _tex,
        options: _options.copyWith(maxWidth: maxWidthEm),
        fontFamilyFallback: fontFamilyFallback,
      );
}

/// What `Math`, `AnimatedMath` and `mathSpan` have in common, which is all but
/// the animation. See `Math` for the parameters.
class MathView extends StatelessWidget {
  /// Creates the widget.
  const MathView(
    this.tex, {
    required this.displayMode,
    required this.fontSize,
    required this.color,
    required this.options,
    required this.softWrap,
    required this.maxWidth,
    required this.minShrinkScale,
    required this.haloColor,
    required this.haloWidth,
    required this.textScaler,
    required this.throwOnError,
    required this.onError,
    required this.cache,
    this.inkPadEm = KatexBoxPainter.inkOverflowPadEm,
    this.animationMode = MathAnimationMode.none,
    this.progress,
    super.key,
  }) : assert(
         minShrinkScale == null || (minShrinkScale > 0 && minShrinkScale <= 1),
         'minShrinkScale must be in (0, 1]',
       );

  final String tex;
  final bool displayMode;
  final double? fontSize;
  final Color? color;
  final KatexOptions? options;
  final bool softWrap;
  final double? maxWidth;
  final double? minShrinkScale;
  final Color? haloColor;
  final double haloWidth;
  final TextScaler? textScaler;
  final bool throwOnError;
  final MathErrorBuilder? onError;
  final MathBoxCache? cache;

  /// The room left around the formula for ink that leaves its box, in em.
  final double inkPadEm;

  /// How the formula is revealed.
  final MathAnimationMode animationMode;

  /// How far it is revealed.
  final Animation<double>? progress;

  @override
  Widget build(BuildContext context) {
    // Text runs are measured with the platform's fonts, and one can arrive
    // after the first frame.
    watchFontChanges();
    return ListenableBuilder(
      listenable: PaintingBinding.instance.systemFonts,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final source = MathSource.of(
      context,
      tex,
      displayMode: displayMode,
      throwOnError: throwOnError,
      options: options,
      cache: cache,
    );
    final BoxNode box;
    try {
      box = source.layOut();
    } on Object catch (error) {
      if (throwOnError) rethrow;
      return _MathError(
        details: MathErrorDetails(tex: tex, error: error),
        onError: onError,
        fontSize: fontSize,
        textScaler: textScaler,
      );
    }
    Widget leaf(MathWrapper wrap) => MathLeaf(
      label: tex,
      wrap: wrap,
      geometry: (
        box: box,
        fontSize: (textScaler ?? MediaQuery.textScalerOf(context)).scale(
          fontSize ?? style.fontSize ?? kDefaultFontSize,
        ),
        softWrap: softWrap,
        maxWidth: maxWidth,
        minShrinkScale: minShrinkScale,
        inkPadEm: inkPadEm,
      ),
      ink: (
        color: color ?? style.color ?? const Color(0xFF000000),
        haloColor: haloColor,
        haloWidth: haloWidth,
        fontFamilyFallback: source.fontFamilyFallback,
        animationMode: animationMode,
        progress: progress,
      ),
    );
    if (throwOnError || (!softWrap && maxWidth == null)) {
      return leaf(source.layOut);
    }
    // A wrap can fail during layout or intrinsic measurement. Keep the
    // unwrapped metrics for this frame and build the error widget next frame.
    Object? failure;
    return StatefulBuilder(
      builder: (context, update) {
        if (failure case final Object error) {
          return _MathError(
            details: MathErrorDetails(tex: tex, error: error),
            onError: onError,
            fontSize: fontSize,
            textScaler: textScaler,
          );
        }
        return leaf((width) {
          if (failure != null) return box;
          try {
            return source.layOut(width);
          } on Object catch (error) {
            failure = error;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) update(() {});
            });
            return box;
          }
        });
      },
    );
  }
}

/// The source in red, or what the host shows for it.
class _MathError extends StatelessWidget {
  const _MathError({
    required this.details,
    required this.onError,
    required this.fontSize,
    required this.textScaler,
  });

  final MathErrorDetails details;
  final MathErrorBuilder? onError;
  final double? fontSize;
  final TextScaler? textScaler;

  @override
  Widget build(BuildContext context) {
    final onError = this.onError;
    if (onError == null) {
      return Text(
        details.tex,
        textScaler: textScaler,
        style: TextStyle(color: _errorColor, fontSize: fontSize),
      );
    }
    final media = MediaQuery.maybeOf(context);
    if (textScaler == null || media == null) return onError(context, details);
    // The text in the host's widget is scaled like the formula would be.
    return MediaQuery(
      data: media.copyWith(textScaler: textScaler),
      child: Builder(builder: (context) => onError(context, details)),
    );
  }
}
