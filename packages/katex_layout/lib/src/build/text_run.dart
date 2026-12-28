/// Measuring text that is drawn as whole shaped runs instead of single glyphs.
///
/// ## Why this exists
/// KaTeX's fonts cover ASCII, some Greek and a handful of symbols. For every
/// other character KaTeX only guesses a size: a lookalike letter for Cyrillic,
/// the width of `M` for the scripts in `unicodeScripts.ts`, nothing at all for
/// the rest. In a browser the guess does no harm. `buildCommon.tryCombineChars`
/// joins neighbouring characters into one DOM text node, and the browser picks
/// a font, shapes the string and lays it out with the real widths.
///
/// This port has no browser, so a character placed on its own at a guessed
/// width ends up apart from its neighbours or on top of them, and Arabic
/// letters never join, Devanagari conjuncts never form and Thai marks never
/// reach their letter. The text has to reach the backend as ONE string, a
/// `TextRunNode`. `findTextRuns` decides which characters go into one.
///
/// ## What this is not
/// The run is drawn with whatever font the platform has, so it does not match
/// the KaTeX fonts, exactly as in KaTeX itself. Its width is only as good as
/// the measurer supplied; without one it is estimated.
/// See [defaultTextRunMeasurer].
library;

import 'dart:math' as math;

import 'package:katex_layout/src/font/font_metrics.dart';
import 'package:katex_layout/src/font/font_types.dart';
import 'package:meta/meta.dart';

/// Measured dimensions of a text run, in em (before the size multiplier).
@immutable
final class TextRunMetrics {
  /// Creates metrics for a text run.
  const TextRunMetrics({
    required this.width,
    required this.height,
    required this.depth,
  });

  /// Horizontal advance, in em.
  final double width;

  /// Extent above the baseline, in em.
  final double height;

  /// Extent below the baseline, in em.
  final double depth;

  @override
  String toString() =>
      'TextRunMetrics(w: ${width.toStringAsFixed(4)}, '
      'h: ${height.toStringAsFixed(4)}, d: ${depth.toStringAsFixed(4)})';
}

/// Text to measure, for a [TextRunMeasurer].
///
/// Equal requests have equal measures, so it can key a cache.
@immutable
final class TextRunRequest {
  /// Creates a request. The layout does this; it is public for your tests.
  const TextRunRequest(
    this.text, {
    this.font = const KatexFont(KatexFontFamily.main, KatexFontVariant.regular),
    this.rtl = false,
  });

  /// The text, in reading order. It is drawn as one string.
  final String text;

  /// The KaTeX font for the letters it has.
  ///
  /// A run with Latin letters in it has another width in `\textbf{}` than in
  /// `\text{}`.
  final KatexFont font;

  /// Whether the run reads from right to left.
  ///
  /// This is the direction it is drawn in, so measure it in this one: a run can
  /// have letters of both directions.
  final bool rtl;

  @override
  bool operator ==(Object other) =>
      other is TextRunRequest &&
      text == other.text &&
      font == other.font &&
      rtl == other.rtl;

  @override
  int get hashCode => Object.hash(text, font, rtl);

  @override
  String toString() => 'TextRunRequest($text, ${font.fontName}, rtl: $rtl)';
}

/// Measures text for layout, in em.
///
/// A backend that can shape and measure text (the Flutter painter, via
/// `TextPainter`) should supply one of these through
/// `KatexOptions.measureTextRun`, so the reserved space matches what is
/// actually drawn. Pure-Dart callers get [defaultTextRunMeasurer].
typedef TextRunMeasurer = TextRunMetrics Function(TextRunRequest run);

/// The fallback measurer: an estimate from typical letters of each script.
///
/// The width is necessarily wrong for a proportional script, since it cannot
/// know the font the backend will pick. It errs slightly wide, because a small
/// gap after the run reads far better than the next atom overlapping it.
///
/// The height and depth are good enough for any backend, and most text engines
/// only report the line height of the font, which is up to twice as tall as
/// the letters and would put `\left( \right)` far too large around a word.
TextRunMetrics defaultTextRunMeasurer(TextRunRequest run) {
  var width = 0.0;
  var height = 0.0;
  var depth = 0.0;
  _Script? script;
  for (final rune in run.text.runes) {
    final isMark = _isMark(rune);
    // A shared mark, such as U+0301, belongs to the letter it stands on.
    if (!isMark || script == null) script = _scriptOf(rune);
    if (!isMark && !_isInvisible(rune)) width += _advance(rune, script);
    if (_isSpace(rune) || _isInvisible(rune)) continue;
    final extent = _extent(rune, script, isMark: isMark);
    height = math.max(height, extent.$1);
    depth = math.max(depth, extent.$2);
  }
  return TextRunMetrics(width: width, height: height, depth: depth);
}

double _advance(int rune, _Script script) {
  if (rune > 0xffff) return script.advance;
  // In math mode this answers for KaTeX's own glyphs and for Cyrillic, by a
  // Latin lookalike, but not with the `M` it uses for whole scripts.
  final letter = String.fromCharCode(rune);
  return getCharacterMetrics(letter, _main, ParseMode.math)?.width ??
      script.advance;
}

(double, double) _extent(int rune, _Script script, {required bool isMark}) {
  if (hasGlyph(rune, _main)) {
    final own = getCharacterMetricsByCode(rune, _main, ParseMode.math)!;
    return (own.height, own.depth);
  }
  if (isMark) return script.marked;
  return _isAccentedCapital(rune) ? script.marked : script.plain;
}

/// Whether [rune] is a Vietnamese, Greek or Cyrillic capital with an accent on
/// top of it.
bool _isAccentedCapital(int rune) {
  final letter = String.fromCharCode(rune);
  return rune >= 0x1e00 && rune <= 0x1fff && letter.toLowerCase() != letter ||
      'ЀЁЃЇЌЍЎЙҐ'.contains(letter);
}

const _main = 'Main-Regular';

/// How large the letters of a script are, in em.
///
/// Heights and depths were read from the outlines of the Noto fonts, which
/// Android ships, on words that use the tallest and deepest stacks in common
/// use. Other system fonts draw the same letters at a similar size, because
/// they all have to sit next to Latin text.
class _Script {
  const _Script(this.advance, this.plain, this.marked);

  /// The advance of a typical letter.
  final double advance;

  /// The height and depth of the letters alone.
  final (double, double) plain;

  /// The height and depth once letters carry vowel signs, tone marks,
  /// subscript letters or accents.
  final (double, double) marked;
}

const _alphabetic = _Script(0.6, (0.82, 0.24), (1.02, 0.24));
const _wide = _Script(1, (0.88, 0.12), (0.88, 0.12));
const _hebrew = _Script(0.55, (0.8, 0.22), (0.8, 0.25));
const _arabic = _Script(0.5, (0.95, 0.4), (1.2, 0.4));
const _indic = _Script(0.65, (0.8, 0.3), (0.92, 0.48));
const _tamil = _Script(1.2, (0.85, 0.35), (0.92, 0.48));
const _thai = _Script(0.6, (0.85, 0.28), (1.05, 0.3));
const _lao = _Script(0.6, (0.85, 0.28), (1.12, 0.3));
const _tibetan = _Script(0.6, (0.9, 0.3), (1, 0.8));
const _myanmar = _Script(0.85, (1, 0.55), (1, 0.55));
const _khmer = _Script(0.65, (0.88, 0.3), (0.95, 0.55));
const _balinese = _Script(1, (0.95, 0.1), (1.02, 0.95));
const _sundanese = _Script(0.75, (0.77, 0.25), (1, 0.4));
const _javanese = _Script(1, (0.77, 0.3), (1.02, 0.92));

/// The scripts that differ from [_alphabetic], as `(first, last, script)` in
/// code point order. Everything else stands on the line like Latin.
const List<(int, int, _Script)> _scripts = [
  (0x0590, 0x05ff, _hebrew),
  (0x0600, 0x08ff, _arabic), // Arabic, Syriac, Thaana, NKo and extensions
  (0x0900, 0x0b7f, _indic), // Devanagari to Odia
  (0x0b80, 0x0bff, _tamil),
  (0x0c00, 0x0cff, _indic), // Telugu, Kannada
  (0x0d00, 0x0dff, _tamil), // Malayalam, Sinhala
  (0x0e00, 0x0e7f, _thai),
  (0x0e80, 0x0eff, _lao),
  (0x0f00, 0x0fff, _tibetan),
  (0x1000, 0x109f, _myanmar),
  (0x1100, 0x11ff, _wide), // Hangul Jamo
  (0x1780, 0x17ff, _khmer),
  (0x1b00, 0x1b7f, _balinese),
  (0x1b80, 0x1bbf, _sundanese),
  (0x2e80, 0xa4cf, _wide), // CJK, kana, Bopomofo, Yi
  (0xa8e0, 0xa8ff, _indic),
  (0xa960, 0xa97f, _wide),
  (0xa980, 0xa9df, _javanese),
  (0xa9e0, 0xa9ff, _myanmar),
  (0xaa60, 0xaa7f, _myanmar),
  (0xac00, 0xd7ff, _wide), // Hangul syllables
  (0xf900, 0xfaff, _wide),
  (0xfb1d, 0xfb4f, _hebrew),
  (0xfb50, 0xfdff, _arabic),
  (0xfe30, 0xfe4f, _wide),
  (0xfe70, 0xfeff, _arabic),
  (0xff00, 0xff60, _wide),
  (0xffe0, 0xffe6, _wide),
  (0x1f000, 0x1faff, _wide), // Emoji
  (0x20000, 0x3ffff, _wide),
];

_Script _scriptOf(int rune) {
  for (final (first, last, script) in _scripts) {
    if (rune < first) break;
    if (rune <= last) return script;
  }
  return _alphabetic;
}

final RegExp _mark = RegExp(r'^\p{M}$', unicode: true);

bool _isMark(int rune) =>
    rune >= 0x300 && _mark.hasMatch(String.fromCharCode(rune));

bool _isSpace(int rune) => rune == 0x20 || rune == 0xa0;

/// Joiners, direction marks and the like, which have no width of their own.
bool _isInvisible(int rune) =>
    rune >= 0x200b && rune <= 0x200f ||
    rune >= 0x202a && rune <= 0x202e ||
    rune >= 0x2060 && rune <= 0x206f ||
    rune == 0xfeff;

/// Unicode blocks of cursive or right-to-left scripts.
///
/// Ranges are `[start, end]` inclusive, flattened.
const List<int> _complexScriptBlocks = [
  0x0590, 0x05ff, // Hebrew
  0x0600, 0x06ff, // Arabic
  0x0700, 0x074f, // Syriac
  0x0750, 0x077f, // Arabic Supplement
  0x0780, 0x07bf, // Thaana
  0x07c0, 0x07ff, // NKo
  0x0800, 0x083f, // Samaritan
  0x0840, 0x085f, // Mandaic
  0x08a0, 0x08ff, // Arabic Extended-A
  0xfb1d, 0xfdff, // Hebrew/Arabic presentation forms A
  0xfe70, 0xfeff, // Arabic presentation forms B
];

/// Whether [codepoint] belongs to a cursive or right-to-left script.
///
/// The builder does not ask this: every character without a KaTeX glyph is
/// drawn in a shaped run.
bool isComplexScript(int codepoint) {
  for (var i = 0; i < _complexScriptBlocks.length; i += 2) {
    if (codepoint >= _complexScriptBlocks[i] &&
        codepoint <= _complexScriptBlocks[i + 1]) {
      return true;
    }
  }
  return false;
}

/// Whether [codepoint] is right-to-left. Covers the Hebrew and Arabic-family
/// blocks above.
bool isRtl(int codepoint) =>
    (codepoint >= 0x0590 && codepoint <= 0x08ff) ||
    (codepoint >= 0xfb1d && codepoint <= 0xfdff) ||
    (codepoint >= 0xfe70 && codepoint <= 0xfeff);
