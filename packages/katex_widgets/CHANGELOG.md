# Changelog

`katex_widgets` is a fork of
[`katex`](https://github.com/orestesgaolin/katex) 1.0.0, the Flutter package. Its
versions start again at 0.1.0; the history before the fork is at the end of this
file.

## 0.1.0

The first release of the fork.

Changed since `katex` 1.0.0, breaking:

- The package is `katex_widgets`, and its library is
  `package:katex_widgets/katex_widgets.dart`.
- `Math`, `AnimatedMath` and `mathSpan` take the same parameters and behave the
  same.
- The default size is that of the surrounding `DefaultTextStyle`. It was 20 for
  `Math` and 16 for `mathSpan`.
- Formulas follow the text size setting of the user. Pass
  `textScaler: TextScaler.noScaling` to keep them as they were.
- `onError` is a `MathErrorBuilder` everywhere: it gets the context and
  `MathErrorDetails`, with the source and the error.
- An unknown command in a `mathSpan` is red among the rest of the formula, as in
  `Math`. It made the whole formula an error.
- `MathAnimationMode` is a class with constants, so a later release can add to
  it. A `switch` over it needs a `_` case.
- The library exports less: only what is documented.
- `ParseError` is `KatexParseException`, and `kInkOverflowPadEm` is
  `KatexBoxPainter.inkOverflowPadEm`.

Added:

- `softWrap` and `maxWidth` wrap a long formula where TeX allows a break, and
  `minShrinkScale` shrinks one that is still too wide.
- `haloColor` and `haloWidth` draw an outline behind the formula.
- `options` takes macros, `trust` and the other `KatexOptions`.
- Text in every script, shaped as whole words at its real width. Letters the
  KaTeX fonts lack come from the `fontFamilyFallback` of the surrounding text
  style, then from the serif fonts of KaTeX's stylesheet, then from the platform.
  A formula is laid out again when a font arrives later, as on the web.
- `MathBoxCache` keeps layouts, by formula and options, and can be yours.
- Formulas have a label for screen readers.

Fixed:

- Formulas have an intrinsic size, so they work in an `IntrinsicWidth`, a dialog
  or a `Table`, also with `softWrap` and in a paragraph.
- `Math` and `AnimatedMath` line up with text in a `Row` that aligns on the
  baseline.
- `AnimatedMath` does not play again when only its colour or size changes.

# Before the fork: `katex`

## 1.0.0

Initial release. A Flutter widget that renders LaTeX math using the pure-Dart
[`katex_dart`](https://pub.dev/packages/katex_dart) package.

- `Math(tex, {displayMode, fontSize, color, onError, throwOnError})` widget.
- Paints the `katex_dart` box tree directly via a `CustomPainter` (`TextPainter` for glyphs,
  `Canvas.drawRect` for rules, `Canvas.drawPath` for stretchy SVG geometry) — no re-parsing.
- Bundles the KaTeX glyph fonts (SIL OFL) as package fonts.
- Painter layout matches the `katex_dart` SVG serializer (verified) so Flutter and SVG agree.
