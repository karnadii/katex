/// Font families and variants used by KaTeX, ported to Dart.
///
/// KaTeX organises glyphs into a handful of TrueType font files named
/// `KaTeX_<Family>-<Variant>` (e.g. `KaTeX_Main-Regular`,
/// `KaTeX_Math-Italic`). The combination of [KatexFontFamily] and
/// [KatexFontVariant] identifies one of those files; `fontName` produces the
/// `<Family>-<Variant>` key used by the metric tables (see
/// `font_metrics_data.g.dart`), and `fontFileName` produces the on-disk asset
/// name.
library;

import 'package:meta/meta.dart';

/// The KaTeX font families.
///
/// Names mirror the `KaTeX_<Family>` prefix of the shipped `.ttf` files.
@immutable
final class KatexFontFamily {
  const KatexFontFamily._(this.name, this.familyName);

  /// Upright text and most symbols.
  static const main = KatexFontFamily._('main', 'Main');

  /// Math italic letters.
  static const math = KatexFontFamily._('math', 'Math');

  /// The AMS symbols and blackboard bold.
  static const ams = KatexFontFamily._('ams', 'AMS');

  /// Delimiters and operators, first size.
  static const size1 = KatexFontFamily._('size1', 'Size1');

  /// Delimiters and operators, second size.
  static const size2 = KatexFontFamily._('size2', 'Size2');

  /// Delimiters, third size.
  static const size3 = KatexFontFamily._('size3', 'Size3');

  /// Delimiters, fourth size, and the pieces of taller ones.
  static const size4 = KatexFontFamily._('size4', 'Size4');

  /// `\mathcal`.
  static const caligraphic = KatexFontFamily._('caligraphic', 'Caligraphic');

  /// `\mathfrak`.
  static const fraktur = KatexFontFamily._('fraktur', 'Fraktur');

  /// `\mathsf`.
  static const sansSerif = KatexFontFamily._('sansSerif', 'SansSerif');

  /// `\mathscr`.
  static const script = KatexFontFamily._('script', 'Script');

  /// `\mathtt`.
  static const typewriter = KatexFontFamily._('typewriter', 'Typewriter');

  /// The name of this value, for debugging.
  final String name;

  /// The capitalised family token used in font file / metric keys.
  final String familyName;

  @override
  String toString() => 'KatexFontFamily.$name';
}

/// The weight/shape variant of a font file.
///
/// Mirrors the `-<Variant>` suffix of the shipped `.ttf` files. Not every
/// family ships every variant (e.g. the `Size*` families are regular-only).
enum KatexFontVariant {
  /// Upright, normal weight.
  regular('Regular'),

  /// Upright, bold.
  bold('Bold'),

  /// Slanted, normal weight.
  italic('Italic'),

  /// Slanted, bold.
  boldItalic('BoldItalic');

  const KatexFontVariant(this.variantName);

  /// The variant token used in font file / metric keys.
  final String variantName;
}

/// A concrete (family, variant) pair identifying a single KaTeX font file.
@immutable
final class KatexFont {
  /// The font file of [family] in [variant].
  const KatexFont(this.family, this.variant);

  /// The family, such as `Main`.
  final KatexFontFamily family;

  /// The weight and slant.
  final KatexFontVariant variant;

  /// The `<Family>-<Variant>` key used by the metric map, e.g.
  /// `Main-Regular`, `Math-Italic`.
  String get fontName => '${family.familyName}-${variant.variantName}';

  /// The CSS/asset font-family string, e.g. `KaTeX_Main`.
  String get cssFamily => 'KaTeX_${family.familyName}';

  /// The on-disk asset file name, e.g. `KaTeX_Main-Regular.ttf`.
  String get fontFileName => 'KaTeX_$fontName.ttf';

  @override
  bool operator ==(Object other) =>
      other is KatexFont && other.family == family && other.variant == variant;

  @override
  int get hashCode => Object.hash(family, variant);

  @override
  String toString() => 'KatexFont($fontName)';
}
