/// Shaping and measurement of the text the KaTeX fonts have no glyphs for.
///
/// The pure-Dart core lays out from static KaTeX font metric tables, so it can
/// only estimate the width of other scripts with `defaultTextRunMeasurer`.
///
/// Flutter can do better. [flutterTextRunMeasurer] measures the run with the
/// same `TextPainter` configuration [buildTextRunPainter] later paints it with,
/// so the reserved box matches the ink. The `Math` widget installs it via
/// `KatexOptions.measureTextRun`.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_katex/src/font_mapping.dart';
import 'package:katex_layout/katex_layout.dart';

/// The em size measurements are taken at.
///
/// Measuring at a large pixel size keeps the result clear of font hinting and
/// of `TextPainter` rounding its width up to a whole pixel; the metrics are
/// scaled back to em by dividing by this.
const double _measureFontSizePx = 1000;

/// Font families to try for the letters the KaTeX fonts lack, most preferred
/// first.
///
/// Empty by default, which leaves the choice to KaTeX's own font list and then
/// to the platform's font fallback — the right behavior on a real device, where
/// the system ships faces for most scripts.
///
/// Set this when that is not good enough: to pin a specific typeface, to bundle
/// a font with the app for a script the device lacks or for consistent
/// rendering across platforms, or to make runs render under `flutter_test`,
/// which has no system fallback at all and otherwise draws tofu.
///
/// ```dart
/// katexTextRunFontFamilies = ['Noto Naskh Arabic', 'Amiri'];
/// ```
List<String> katexTextRunFontFamilies = <String>[];

/// How often the fonts of the platform have changed since [watchFontChanges].
///
/// A font can arrive after the first frame: Flutter on the web downloads one
/// for each script it meets. A box tree laid out before that has the widths of
/// another font, so `MathBoxCache` keeps this number next to the tree.
int get fontChanges => _fontChanges;
int _fontChanges = 0;

/// Starts counting [fontChanges]. The widgets call this; it needs a binding,
/// which a cache that is warmed before `runApp` does not have yet.
void watchFontChanges() {
  if (_isWatchingFonts) return;
  _isWatchingFonts = true;
  PaintingBinding.instance.systemFonts.addListener(() => _fontChanges++);
}

bool _isWatchingFonts = false;

/// The serif fonts KaTeX's stylesheet lists after `KaTeX_Main`, so letters such
/// as `ł`, Cyrillic and Greek match the text around them.
const List<String> _serifFamilies = ['Times New Roman', 'serif'];

/// Builds the `TextPainter` used to shape [text] at [fontSizePx].
///
/// [foreground], when given, paints the text with that [Paint] instead of a
/// flat [color]; the halo pass uses it to stroke the run.
///
/// The letters KaTeX has come from [font], the others from
/// [katexTextRunFontFamilies] or the platform.
TextPainter buildTextRunPainter(
  String text,
  double fontSizePx, {
  Color color = const Color(0xFF000000),
  bool rtl = false,
  Paint? foreground,
  KatexFont font = const KatexFont(
    KatexFontFamily.main,
    KatexFontVariant.regular,
  ),
}) {
  final isBold =
      font.variant == KatexFontVariant.bold ||
      font.variant == KatexFontVariant.boldItalic;
  final isItalic =
      font.variant == KatexFontVariant.italic ||
      font.variant == KatexFontVariant.boldItalic;
  return TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: fontSizePx,
        // A `foreground` paint (the halo's stroke) replaces the fill colour.
        color: foreground == null ? color : null,
        foreground: foreground,
        // The upright file: Flutter does not know that the bold and italic
        // files are, and would slant or thicken their letters once more.
        fontFamily: 'packages/$katexFlutterPackage/${font.cssFamily}-Regular',
        fontWeight: isBold ? FontWeight.w700 : FontWeight.w400,
        fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
        fontFamilyFallback: [
          ...katexTextRunFontFamilies,
          if (font.family == KatexFontFamily.main) ..._serifFamilies,
        ],
      ),
    ),
    textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    textAlign: TextAlign.left,
  )..layout();
}

/// Measures [text] by shaping it exactly as it will be painted.
///
/// Only the width is measured. A `TextPainter` knows the line height of a font
/// but not how tall the letters are, and fonts for scripts with stacked marks
/// have lines of up to twice their letters. The height and depth therefore come
/// from [defaultTextRunMeasurer].
TextRunMetrics flutterTextRunMeasurer(String text, {KatexFont? font}) {
  final tp = buildTextRunPainter(
    text,
    _measureFontSizePx,
    rtl: text.runes.any(isRtl),
    font:
        font ?? const KatexFont(KatexFontFamily.main, KatexFontVariant.regular),
  );
  final estimate = defaultTextRunMeasurer(text);
  final ascent =
      tp.computeDistanceToActualBaseline(TextBaseline.alphabetic) /
      _measureFontSizePx;
  final width = tp.width / _measureFontSizePx;
  tp.dispose();
  return TextRunMetrics(
    width: width,
    // Nastaliq fonts set the words of a line on a slope, up to 1.4 em high. No
    // other common font has a line this tall.
    height: ascent > 1.6
        ? math.max(estimate.height, 0.75 * ascent)
        : estimate.height,
    depth: estimate.depth,
  );
}
