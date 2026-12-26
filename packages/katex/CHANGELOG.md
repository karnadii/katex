# Changelog

## Unreleased (fork `main`)

- Text in other scripts is shaped as whole words and takes its real width. The
  letters KaTeX has come from its fonts, the others from
  `katexTextRunFontFamilies`, then the serif fonts of KaTeX's stylesheet, then
  the platform. `AnimatedMath` and `mathSpan` measure such text too, and `Math`
  and `AnimatedMath` lay it out again when a font arrives later, as on the web.
- `Math` gains `haloColor`, `haloWidth`, `minShrinkScale` and `cache`, and
  paints with a semantics label of the source.
- `MathBoxCache` replaces the global render cache: injectable, LRU, keyed on
  `(tex, KatexOptions)`.
- The halo pass is an explicit paint parameter, not painter state.
- Removed the RaTeX-compatible surface (`KaTeXWidget`, `KaTeXEngine`,
  `KaTeXDisplayList`, `KaTeXException`, `initKaTeX`, `kaTeXRenderCache`).

## 1.0.0

Initial release. A Flutter widget that renders LaTeX math using the pure-Dart
[`katex_dart`](https://pub.dev/packages/katex_dart) package.

- `Math(tex, {displayMode, fontSize, color, onError, throwOnError})` widget.
- Paints the `katex_dart` box tree directly via a `CustomPainter` (`TextPainter` for glyphs,
  `Canvas.drawRect` for rules, `Canvas.drawPath` for stretchy SVG geometry) — no re-parsing.
- Bundles the KaTeX glyph fonts (SIL OFL) as package fonts.
- Painter layout matches the `katex_dart` SVG serializer (verified) so Flutter and SVG agree.
