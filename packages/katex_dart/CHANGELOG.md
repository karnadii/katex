# Changelog

## Unreleased (fork `main`)

- **Breaking:** `BoxNode` is `sealed` again, so switches over it are
  exhaustive. New node types (`TextRunNode`) must be handled by consumers.
- `KatexOptions` is `@immutable` and gains `copyWith` and value equality
  (`macros` by content; `measureTextRun`, `strict` and `trust` by identity).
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
  `StyledTextRunMeasurer` is a `TextRunMeasurer` that is told the font.
- Automatic line breaking (`KatexOptions.maxWidth`), `{CD}`, `\tag`, automatic equation numbers, `gather`,
  `equation`, `smallmatrix`, `\oiint`/`\oiiint`, stacked single-arrow
  delimiters, and the accent, `\c`, `\phantom` and astral-glyph fixes.
- `KatexOptions.preserveInlineTags` keeps inline `\tag` input loadable for
  lossless editors instead of throwing; the default still matches KaTeX.
- `SpanNode.sourceId` (from `\htmlId`) and the public `parseToNodes` /
  `renderNodesToBox` API.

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
