# katex_layout

A pure-Dart port of [KaTeX](https://katex.org). Parses LaTeX math into a backend-agnostic
**box tree** and serializes it to SVG — with **no Flutter dependency**, so it runs in CLI,
server, and web/SSR contexts. For a Flutter widget, see
[`katex_widgets`](https://github.com/karnadii/katex/tree/main/packages/katex_widgets).

This is a fork of [`katex_dart`](https://pub.dev/packages/katex_dart) by Dominik Roszkowski. It
adds automatic line breaking, text in every script a backend has a font for, `{CD}`, `\tag` and
equation numbers, a public parse tree, and a typed API. See the [changelog](CHANGELOG.md).

It is an independent fork, and not affiliated with the KaTeX project.

## Usage

```dart
import 'package:katex_layout/katex_layout.dart';

void main() {
  // Primary API: a backend-agnostic box tree (height/depth/width in em).
  final box = renderToBox(r'\frac{a}{b}', options: const KatexOptions(displayMode: true));

  // Self-contained SVG (KaTeX fonts embedded via @font-face).
  final svg = renderToSvg(r'\sum_{i=0}^n i', options: const KatexOptions(displayMode: true));

  // Wrap a long expression: `maxWidth` is a budget in EM, and breaks land only
  // at TeX's opportunities — after a top-level binary operator or relation, or
  // an explicit \allowbreak. A root SpanNode contains the VListNode of lines.
  final wrapped = renderToBox(r'a + b + c = d + e + f', options: const KatexOptions(maxWidth: 8));
}
```

### Errors

`renderToBox` and `renderToSvg` throw a `KatexParseException` for source they cannot parse. With
`KatexOptions(throwOnError: false)` they show that source in red instead, and an unknown
command is red in the middle of an otherwise good formula.

### Macros, strictness and trust

```dart
final options = KatexOptions(
  macros: {r'\RR': r'\mathbb{R}', r'\norm': r'\lVert #1\rVert'},
  strict: KatexStrict.warn,
  trust: KatexTrust.when((request) => request.protocol == 'https'),
);
```

Nothing is trusted by default: `\href`, `\url`, `\includegraphics` and the `\html…` commands need
`trust`.

### Drawing the box tree yourself

`BoxNode` and `ParseNode` gain types over time, so a `switch` over them needs a `_` case.

```dart
void draw(BoxNode node) {
  switch (node) {
    case GlyphNode(:final text, :final font):
      // …
    case HBoxNode(:final children):
      children.forEach(draw);
    // …
    case _:
      break;
  }
}
```

See [`example/`](example/) for a complete runnable program.

## CLI

```sh
dart run katex_layout "\frac{a}{b}" > out.svg
dart run katex_layout --display "\int_0^1 x^2\,dx" -o integral.svg
```

## How it works

`Lexer → MacroExpander → Parser → parse-node AST → builders → box tree → SVG`. The box tree
(`BoxNode`: `GlyphNode`, `HBoxNode`, `VListNode`, `RuleNode`, `SpanNode`, `SvgPathNode`) is the primary
public model — both the SVG serializer and the separate [`katex_widgets`](https://github.com/karnadii/katex/tree/main/packages/katex_widgets)
Flutter painter are pure consumers of it. Box dimensions are verified against original KaTeX
(pinned 0.17.0).

## Status

Covers a broad MVP of KaTeX (fractions, scripts, roots, big operators, delimiters, accents,
fonts, environments, …). Full command/macro coverage and stretchy-glyph stacking are incremental.

## License

MIT (this port) — see `LICENSE`. Ported from KaTeX (MIT). Bundled fonts are SIL OFL; see
`assets/fonts/OFL.txt`.

### External images

SVG output embeds its KaTeX fonts. If you explicitly trust
`\includegraphics`, the SVG references the image URL and is no longer
self-contained. A viewer may request that URL.

### Numeric limits

User dimensions above one million em in magnitude and array stretch factors
outside 0 to one million are rejected to leave room for layout and scaling.
The alignment environments accept 1 to 10,000 declared pairs of columns.
