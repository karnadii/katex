# Changelog

## Unreleased (fork `main`)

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
