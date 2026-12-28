# KaTeX for Dart and Flutter

A port of [KaTeX](https://katex.org) to Dart: LaTeX math as an SVG without Flutter (command line,
server, web), and as Flutter widgets.

| Package                                    | What it is                                                            |
| ------------------------------------------ | --------------------------------------------------------------------- |
| [`katex_layout`](packages/katex_layout)    | Pure Dart: LaTeX → parse tree → box tree → SVG.                       |
| [`flutter_katex`](packages/flutter_katex)  | Flutter widgets that paint the box tree.                              |

This is a fork of [orestesgaolin/katex](https://github.com/orestesgaolin/katex) by Dominik
Roszkowski, published there as `katex_dart` and `katex`. The fork adds line breaking, text in every
script, more of KaTeX, and an API meant to stay stable. The line breaking and the first support for
complex scripts were contributed by MELLATI Fatah. The
[live demo](https://orestesgaolin.github.io/katex/) is of the original.

[`PLAN.md`](PLAN.md) describes the architecture, and [`tickets/BOARD.md`](tickets/BOARD.md) how the
original was built.

## Reference oracle

[`reference/`](reference) vendors a pinned KaTeX via npm and renders a shared test gallery
to **reference PNGs + metrics JSON**. Both Dart renderers are verified against these
original-KaTeX fixtures (numerically and visually).

## Quick start

```sh
cd packages/katex_layout
dart pub get
dart run katex_layout "\frac{a}{b}" > out.svg
```

## Comparison with other Flutter math libraries

Two established options take very different approaches from this one.

### vs `flutter_math` / `flutter_math_fork`

[`flutter_math`](https://github.com/simpleclub/flutter_math) (now unmaintained) and its active
community fork [`flutter_math_fork`](https://pub.dev/packages/flutter_math_fork) are the closest
analog: like this project, **their TeX parser is a Dart port of KaTeX's parser**. The two diverge in
_how they render_, which is the main reason this project exists.

|                                   | flutter_math(\_fork)                                                                                                      | this project (`katex_layout` + `flutter_katex`)                                                                            |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| TeX parser                        | KaTeX parser ported to Dart                                                                                               | KaTeX parser freshly ported to Dart                                                                                 |
| Layout / rendering                | KaTeX layout reimplemented directly on Flutter **`RenderObject`s**                                                        | KaTeX layout ported to a **backend-agnostic box tree**, then SVG _or_ a Flutter painter                             |
| Runs without Flutter              | No — Flutter-coupled                                                                                                      | **Yes** — pure-Dart `katex_layout` renders to **SVG** with zero Flutter dependency (CLI / server / web / SSR)              |
| Output targets                    | Flutter widgets only                                                                                                      | **SVG** (pure Dart) **and** a Flutter widget                                                                        |
| Flutter web                       | tested on the legacy DomCanvas renderer; ["expected to break with CanvasKit"](https://github.com/simpleclub/flutter_math) | renders on **CanvasKit** (`TextPainter` + `Canvas`); the demo site embeds it via CanvasKit                          |
| Selection / copy / TeX round-trip | **Yes** (`SelectableMath`, experimental)                                                                                  | not yet                                                                                                             |
| Coverage / maturity               | **mature** — near-complete KaTeX coverage, years of development                                                           | **MVP** — broad but still growing (stretchy geometry, full macro set, more environments are incremental)            |
| Verification                      | —                                                                                                                         | layout **verified against original KaTeX** — per-box dimensions vs a pinned-KaTeX oracle (26/26), plus visual diffs |
| Maintenance                       | original unmaintained; fork active                                                                                        | new / active                                                                                                        |

### vs `flutter_tex`

[`flutter_tex`](https://pub.dev/packages/flutter_tex) is **MathJax-based** (not KaTeX) and takes a
fundamentally different architecture. It renders either through a **WebView** (`TeXView`, for rich
HTML/JS/document content) or, more recently, by turning MathJax output into SVG drawn with
`flutter_svg` (`Math2SVG`/`TeXWidget`). It supports a much **broader** input surface — LaTeX,
MathML, AsciiMath, chemistry, even HTML/JS — and is mature and well-maintained, but it **bundles the
MathJax engine/assets** (and a WebView platform for `TeXView`), so it is heavier and Flutter-bound.

This project is the opposite trade-off: a **native Dart port of KaTeX** — no JS engine, no WebView,
no bundled MathJax — with a small footprint, focused on the KaTeX command set, and, uniquely, a
**pure-Dart SVG path that runs without Flutter at all** (server / CLI / SSR), verified numerically
against KaTeX.

### Which to use?

- Rich documents, HTML/MathJax features, MathML/AsciiMath, or the widest notation coverage →
  **`flutter_tex`**.
- A mature, lightweight **KaTeX** Flutter widget with text selection → **`flutter_math_fork`**.
- LaTeX **without Flutter** (SVG on a server/CLI/SSR), or a fresh KaTeX port verified against KaTeX
  with a CanvasKit-friendly Flutter widget → **this project**. The backend-agnostic box tree is the
  core abstraction; SVG and Flutter are just two consumers of it.

## Licensing

Project code: MIT. Ported from KaTeX (MIT). Vendored fonts: SIL OFL. See `LICENSE`.
