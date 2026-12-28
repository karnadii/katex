# Changelog

`katex_layout` is a fork of
[`katex_dart`](https://github.com/orestesgaolin/katex) 0.1.1. Its versions
start again at 0.1.0; the history before the fork is at the end of this file.

## 0.1.0

The first release of the fork.

Changed since `katex_dart` 0.1.1, breaking:

- The package is `katex_layout`, and its library is
  `package:katex_layout/katex_layout.dart`.
- `throwOnError: false` no longer throws on a syntax error. `renderToBox` and
  `renderToSvg` show the source in red, as KaTeX does. `parseToNodes` has no
  tree to return and still throws.
- `KatexOptions.macros` is a `Map<String, String>`, `strict` is a
  `KatexStrict` and `trust` is a `KatexTrust`. They were `Object`s with the
  accepted types written in a comment. `toSettings()` and `toOptions()` are
  gone from the API.
- The name of a class tells which tree it is in. All nodes of the parse tree end
  in `ParseNode` (`TextNode` is `TextParseNode`), and all of the box tree in
  `Node` (`HBox` and `VList` are `HBoxNode` and `VListNode`). The parse tree is
  exported as a whole, so it can be built by hand.
- `Mode`, `Group`, `StyleStr` and `ColSeparationType` are `ParseMode`,
  `SymbolGroup`, `MathStyle` and `ColumnSeparationType`.
- `ParseError` is `KatexParseException`. It takes a `SourceLocation`, and
  `SourceLocation.input` is the source it points into.
- The tags of an array are `ArrayRowTag`s, and `AlignSpec.align` and
  `LapParseNode.alignment` are enums. They were `Object`s and `String`s.
- `katexGlyphPath` looks up one outline by font and code point. It replaces the
  map `katexGlyphPaths`.
- `options` of the four functions is not nullable. Leave it out for the
  defaults.
- `KatexFontFamily`, `EncloseNotation`, `SvgPreserveAspectRatio` and
  `ColumnSeparationType` are classes with constants, and `BoxNode` and `ParseNode`
  have a hidden subtype. A switch over any of them needs a `_` case, so a later
  release can add to them without breaking yours.
- A `TextRunMeasurer` takes a `TextRunRequest`, with the text, its KaTeX font and
  its direction. It took the text alone, or the font too as a second kind of
  function, and had to guess the direction.
- Classes are `final` unless they are meant to be extended.

Added:

- `KatexOptions` is `@immutable` and gains `copyWith` and value equality
  (`macros` by content, `measureTextRun` by identity).
- Text the KaTeX fonts have no glyphs for is built as whole runs
  (`TextRunNode`) instead of one box per character at a guessed width. This
  draws every script a backend has a font for, in `\text{}` and wherever else
  KaTeX accepts text: Greek, Cyrillic, Thai, Lao, Khmer, Burmese, the Indic and
  Indonesian scripts, kana, Hangul, Han, Arabic, Hebrew, letters such as `ł`
  and `ɓ`, and emoji. Right-to-left text is one run with the Latin words and
  numbers inside it, so its words come in the right order. Letters KaTeX has
  are built as before.
- An accented letter in text is as wide as the letter, as in KaTeX. There was a
  gap after `í`, `ì`, `ï` and `ĺ`.
- `TextRunNode.font` is the KaTeX font for the letters it has, and
  `TextRunNode.sources` ties parts of the run to their `\htmlId`.
- Automatic line breaking (`KatexOptions.maxWidth`), contributed by MELLATI
  Fatah, who also started the support for other scripts.
- `{CD}`, `\tag`, automatic equation numbers, `gather`, `equation`,
  `smallmatrix`, `\oiint`, `\oiiint` and stacked single-arrow delimiters, and
  fixes for accents, `\c`, `\phantom` and characters outside the basic plane.
- `KatexOptions.preserveInlineTags` keeps inline `\tag` input loadable for
  lossless editors instead of throwing; the default still matches KaTeX.
- `SpanNode.sourceId` (from `\htmlId`) and the public `parseToNodes` /
  `renderNodesToBox` API.

# Before the fork: `katex_dart`

## 0.1.1

- Bump `args` to ^2.7.0, `meta` to ^1.18.3

## 0.1.0

Initial release. A fresh pure-Dart port of [KaTeX](https://katex.org) — no Flutter dependency.

- Pipeline: Lexer → MacroExpander → Parser → parse-node AST → builders → backend-agnostic
  **box tree** → SVG.
- Public API: `renderToBox(tex, {options})` and `renderToSvg(tex, {options})` + `KatexOptions`.
- CLI: `dart run katex_dart "\frac{a}{b}"` emits self-contained SVG.
- Coverage: fractions, sub/superscripts (+ primes), roots (+ index), big operators
  (`\sum`/`\int`/`\prod`/`\oint`/`\bigcup`) with limits/nolimits, `\left…\right` and sized
  delimiters, accents (incl. stretchy `\widehat`/`\vec`/`\overrightarrow`), fonts
  (`\mathbf`/`\mathbb`/`\mathcal`/…), colors, sizing/styling, spacing, and environments
  (`matrix`/`pmatrix`/`bmatrix`/`aligned`/`cases`).
- Verified against original KaTeX (pinned 0.17.0): box dimensions match the KaTeX oracle on the
  full test gallery within tolerance (most exactly).
- Vendored KaTeX fonts (SIL OFL) embedded in SVG output via `@font-face`.

Stretchy delimiters/accents beyond the Size4 glyph and the full macro set are incremental
follow-ups.
