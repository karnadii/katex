import 'package:flutter/widgets.dart';
import 'package:katex_widgets/src/math_box_cache.dart';
import 'package:katex_widgets/src/math_error.dart';
import 'package:katex_widgets/src/math_view.dart';
import 'package:katex_layout/katex_layout.dart';

/// A LaTeX formula inside a paragraph, on the baseline of the text.
///
/// ```dart
/// Text.rich(
///   TextSpan(
///     children: [
///       const TextSpan(text: 'Euler wrote '),
///       mathSpan(r'e^{i\pi} + 1 = 0'),
///       const TextSpan(text: '.'),
///     ],
///   ),
/// );
/// ```
///
/// The formula takes its size and colour from the [DefaultTextStyle] around the
/// paragraph. It cannot see the style of the [TextSpan] it is in, so pass
/// [fontSize] and [color] if that has its own. The text size setting of the user
/// applies to it as to the rest of the paragraph.
///
/// The formula is a single unit: it does not wrap with the paragraph, but
/// [maxWidth] can wrap it within itself. All parameters are those of `Math`.
InlineSpan mathSpan(
  String tex, {
  bool displayMode = false,
  double? fontSize,
  Color? color,
  KatexOptions? options,
  double? maxWidth,
  double? minShrinkScale,
  Color? haloColor,
  double haloWidth = 3,
  bool throwOnError = false,
  MathErrorBuilder? onError,
  MathBoxCache? cache,
}) => WidgetSpan(
  alignment: PlaceholderAlignment.baseline,
  baseline: TextBaseline.alphabetic,
  child: Builder(
    builder: (context) {
      // WidgetSpan scales its entire child after layout.
      final size =
          fontSize ?? DefaultTextStyle.of(context).style.fontSize ?? 14;
      final scaled = MediaQuery.textScalerOf(context).scale(size);
      final factor = size > 0 && scaled > 0 ? scaled / size : 1.0;
      return MathView(
        tex,
        displayMode: displayMode,
        fontSize: fontSize,
        color: color,
        options: options,
        softWrap: false,
        maxWidth: maxWidth == null ? null : maxWidth / factor,
        minShrinkScale: minShrinkScale,
        haloColor: haloColor,
        haloWidth: haloWidth,
        // The paragraph scales the widgets in it.
        textScaler: TextScaler.noScaling,
        throwOnError: throwOnError,
        onError: onError,
        cache: cache,
        // As close to the words as letters are.
        inkPadEm: 0,
      );
    },
  ),
);
