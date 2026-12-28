/// Public, user-facing options for the top-level `renderToBox`/`renderToSvg`
/// API, plus the mapping to the internal [Settings] (T-005) and [Options]
/// (T-010).
///
/// This is a small, deliberately-minimal surface (mirroring the subset of
/// KaTeX's settings that the MVP supports): display vs. inline mode, a base
/// font size, an optional color, user macros, and error/strict behaviour.
/// Everything else uses KaTeX's defaults.
library;

import 'package:katex_layout/src/build/options.dart';
import 'package:katex_layout/src/build/text_run.dart';
import 'package:katex_layout/src/build/style.dart';
import 'package:katex_layout/src/parse/parse_error.dart' show ParseError;
import 'package:katex_layout/src/parse/settings.dart';
import 'package:meta/meta.dart';

/// User-facing options for rendering a TeX string.
///
/// Pass an instance to `renderToBox`/`renderToSvg`. All fields are optional;
/// the defaults match KaTeX (inline mode, no color, throw on error).
@immutable
class KatexOptions {
  /// Creates render options.
  const KatexOptions({
    this.displayMode = false,
    this.fontSize = 1.0,
    this.color,
    this.macros,
    this.throwOnError = true,
    this.strict = false,
    this.minRuleThickness = 0.0,
    this.maxSize = double.infinity,
    this.measureTextRun = defaultTextRunMeasurer,
    this.maxWidth = double.infinity,
    this.startingEquationNumber = 1,
    this.leqno = false,
    this.trust = false,
    this.preserveInlineTags = false,
  });

  /// Whether to typeset as display math (`true`) or inline math (`false`,
  /// the default), mirroring KaTeX's `displayMode`.
  final bool displayMode;

  /// A scale applied by [renderToSvg] only (1.0 = normal size). It does not
  /// change the em layout of the box tree: Flutter callers size by pixels per
  /// em at paint time instead. Defaults to `1.0`.
  final double fontSize;

  /// An optional base color (CSS color string) applied to the whole
  /// expression, or `null` to inherit.
  final String? color;

  /// Custom macro definitions passed through to the parser, or `null`.
  final Map<String, Object?>? macros;

  /// Whether to throw a [ParseError] on invalid input (`true`, the default),
  /// mirroring KaTeX's `throwOnError`.
  final bool throwOnError;

  /// Strict / LaTeX-faithfulness mode, mirroring KaTeX's `strict`. One of a
  /// [bool], or one of `"ignore"`/`"warn"`/`"error"`.
  final Object strict;

  /// Minimum rule (bar) thickness in em, mirroring KaTeX's `minRuleThickness`.
  final double minRuleThickness;

  /// Cap on user-specified sizes in em, mirroring KaTeX's `maxSize`.
  final double maxSize;

  /// Measures text the KaTeX fonts have no glyphs for, so the builder can
  /// reserve the right space for it. Defaults to [defaultTextRunMeasurer], a
  /// rough estimate; the Flutter widget supplies a `TextPainter`-backed
  /// measurer so the reserved space matches what it paints.
  final TextRunMeasurer measureTextRun;

  /// Render display math with equation numbers on the left, mirroring
  /// KaTeX's `leqno`.
  final bool leqno;

  /// Trust potentially-dangerous input (`\\href`, `\\url`,
  /// `\\includegraphics`, `\\html*`), mirroring KaTeX's `trust`. Off by
  /// default, like KaTeX: untrusted commands render their names in red
  /// instead of their content. A host must only enable this for input it
  /// already trusts — never for editor content.
  final Object trust;

  /// First automatic equation number handed out in one render.
  ///
  /// KaTeX.js counts equations with a document-level CSS counter; this port
  /// renders each formula independently, so `{equation}` / `{align}` rows
  /// that ask for automatic numbering count from here instead (default 1).
  /// A host that numbers equations across a document passes the running
  /// count for each render.
  final int startingEquationNumber;

  /// Whether inline `\tag` input is tolerated instead of rejected.
  ///
  /// KaTeX throws when `\tag` appears outside display mode. A lossless editor
  /// can set this to keep such documents loadable; the caller is then
  /// responsible for preserving the dropped `\tag{…}` source verbatim.
  /// Defaults to `false`, matching KaTeX.
  final bool preserveInlineTags;

  /// Width budget for **automatic line breaking**, in em. `double.infinity`
  /// (the default) never wraps.
  ///
  /// When finite, a long expression is wrapped onto as many lines as it needs,
  /// breaking only at TeX's break opportunities — after a top-level binary
  /// operator (`+`, `-`, `\times`, …), a top-level relation (`=`, `<`,
  /// `\rightarrow`, …), or an explicit `\allowbreak`. `\nobreak` (and `~`)
  /// suppresses the opportunity next to it, and nothing inside `{...}`, a
  /// fraction, or a `\left…\right` pair is ever broken. A run with no
  /// opportunity in it (a single long `\frac`, say) cannot be split and will
  /// overflow the budget rather than be cut.
  ///
  /// **Units:** em, like everything else in the box tree — *not* pixels.
  /// Divide your pixel budget by the px-per-em you render at:
  /// `maxWidth: availableWidthPx / fontSizePx`. (The `katex` Flutter widget's
  /// `Math(softWrap: true)` does this conversion for you.)
  final double maxWidth;

  /// Returns a copy with the given fields replaced.
  ///
  /// [color] and [macros] can only be replaced, not cleared; build a fresh
  /// [KatexOptions] to drop them.
  KatexOptions copyWith({
    bool? displayMode,
    double? fontSize,
    String? color,
    Map<String, Object?>? macros,
    bool? throwOnError,
    Object? strict,
    double? minRuleThickness,
    double? maxSize,
    TextRunMeasurer? measureTextRun,
    double? maxWidth,
    int? startingEquationNumber,
    bool? leqno,
    Object? trust,
    bool? preserveInlineTags,
  }) => KatexOptions(
    displayMode: displayMode ?? this.displayMode,
    fontSize: fontSize ?? this.fontSize,
    color: color ?? this.color,
    macros: macros ?? this.macros,
    throwOnError: throwOnError ?? this.throwOnError,
    strict: strict ?? this.strict,
    minRuleThickness: minRuleThickness ?? this.minRuleThickness,
    maxSize: maxSize ?? this.maxSize,
    measureTextRun: measureTextRun ?? this.measureTextRun,
    maxWidth: maxWidth ?? this.maxWidth,
    startingEquationNumber:
        startingEquationNumber ?? this.startingEquationNumber,
    leqno: leqno ?? this.leqno,
    trust: trust ?? this.trust,
    preserveInlineTags: preserveInlineTags ?? this.preserveInlineTags,
  );

  /// Value equality over every field, so options can key a cache.
  ///
  /// [macros] is compared by content and [measureTextRun] by identity (a
  /// top-level or static function is canonical).
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KatexOptions &&
          displayMode == other.displayMode &&
          fontSize == other.fontSize &&
          color == other.color &&
          _macrosEqual(macros, other.macros) &&
          throwOnError == other.throwOnError &&
          strict == other.strict &&
          minRuleThickness == other.minRuleThickness &&
          maxSize == other.maxSize &&
          measureTextRun == other.measureTextRun &&
          maxWidth == other.maxWidth &&
          startingEquationNumber == other.startingEquationNumber &&
          leqno == other.leqno &&
          trust == other.trust &&
          preserveInlineTags == other.preserveInlineTags;

  @override
  int get hashCode => Object.hash(
    displayMode,
    fontSize,
    color,
    macros == null
        ? null
        : Object.hashAllUnordered(
            macros!.entries.map((e) => Object.hash(e.key, e.value)),
          ),
    throwOnError,
    strict,
    minRuleThickness,
    maxSize,
    measureTextRun,
    maxWidth,
    startingEquationNumber,
    leqno,
    trust,
    preserveInlineTags,
  );

  static bool _macrosEqual(Map<String, Object?>? a, Map<String, Object?>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) || b[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  /// Maps these options to the internal parser [Settings].
  Settings toSettings() => Settings(
    displayMode: displayMode,
    leqno: leqno,
    trust: trust,
    throwOnError: throwOnError,
    macros: macros,
    strict: strict,
    minRuleThickness: minRuleThickness,
    maxSize: maxSize,
    preserveInlineTags: preserveInlineTags,
  );

  /// Builds the initial build-time [Options] for these render options,
  /// mirroring KaTeX's `buildTree`: displaystyle in [displayMode], else
  /// textstyle, with the configured color, max-size and min-rule-thickness.
  Options toOptions() {
    final settings = toSettings();
    var options = Options.initial(
      style: displayMode ? Style.DISPLAY : Style.TEXT,
      maxSize: settings.maxSize,
      minRuleThickness: settings.minRuleThickness,
      measureTextRun: measureTextRun,
      equationCounter: EquationCounter(startingEquationNumber),
    );
    if (color != null) {
      options = options.withColor(color!);
    }
    return options;
  }
}
