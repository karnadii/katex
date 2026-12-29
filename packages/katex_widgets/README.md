# katex_widgets

LaTeX math widgets for Flutter, drawn with the layout and the fonts of
[KaTeX](https://katex.org). No web view and no JavaScript: the formula is parsed and laid out in
Dart by [`katex_layout`](https://pub.dev/packages/katex_layout), and painted on the canvas.

This is a fork of [`katex`](https://pub.dev/packages/katex) by Dominik Roszkowski. It adds line
breaking, shrink-to-fit, a halo, macros, text in every script and accessibility. See the
[changelog](CHANGELOG.md).

It is an independent fork, and not affiliated with the KaTeX project.

## Usage

```dart
import 'package:katex_widgets/katex_widgets.dart';

Math(r'\frac{a}{b}')
Math(r'\sum_{i=0}^n i', displayMode: true, fontSize: 28)
```

A formula takes its size and colour from the text around it (`DefaultTextStyle`), and follows the
text size setting of the user.

Inside a paragraph, on the baseline of the text:

```dart
Text.rich(
  TextSpan(
    children: [
      const TextSpan(text: 'Euler wrote '),
      mathSpan(r'e^{i\pi} + 1 = 0'),
      const TextSpan(text: '.'),
    ],
  ),
)
```

Piece by piece:

```dart
AnimatedMath(r'\int_0^1 x^2 \, dx')
AnimatedMath(r'a + b = c', stepDuration: Duration(milliseconds: 300))
```

The three take the same parameters, except that a formula in a paragraph has no `softWrap` and no
`textScaler`: the paragraph decides those. See [`example/`](example/) for an app.

### Long formulas

A long formula stays on one line and overflows, as in KaTeX, unless you ask for more:

```dart
Math(tex, softWrap: true)                       // wraps to the width it gets
Math(tex, maxWidth: 200)                        // wraps at 200 logical pixels
Math(tex, softWrap: true, minShrinkScale: 0.7)  // then shrinks, to 70 % at most
```

It is broken only where TeX allows it: after a top-level operator (`+`, `\times`) or relation (`=`,
`<`), or at `\allowbreak`. `\nobreak` and `~` forbid a break. A wide fraction has no such place and
overflows.

`softWrap` needs a bounded width. In a `Row` or a horizontal list, use `maxWidth`.

### Macros and trust

```dart
Math(
  r'x \in \RR',
  options: KatexOptions(
    macros: {r'\RR': r'\mathbb{R}'},
    trust: KatexTrust.when((request) => request.protocol == 'https'),
  ),
)
```

### Invalid input

An unknown command is red among the rest of the formula. Source that cannot be parsed is shown in
red, or as you like:

```dart
Math(tex, onError: (context, details) => Text('Not valid: ${details.error}'))
```

`throwOnError: true` throws a `KatexParseException` instead.

### Text in other scripts

`\text{…}` takes any script. For letters the KaTeX fonts lack, the `fontFamilyFallback` of the
surrounding text style is tried first, then the fonts of the platform.

### On top of a picture

```dart
Math(r'y = \sin x', haloColor: Colors.white)  // an outline behind the formula
```

### Performance

Layouts are kept in `MathBoxCache.shared`, so a formula that is built again, or in another colour or
size, is not parsed again. Pass a `cache` of your own to size it, or to drop it with a document.

### On your own canvas

```dart
final box = MathBoxCache.shared.resolve(r'x^2');
final painter = KatexBoxPainter(box, fontSize: 20, inkPadEm: KatexBoxPainter.inkOverflowPadEm);
painter.paint(canvas, painter.size);
```

## License

MIT, see [`LICENSE`](LICENSE). Ported from KaTeX (MIT). The fonts are under the SIL Open Font
License, see [`fonts/OFL.txt`](fonts/OFL.txt).

### External images

When explicitly trusted, `\includegraphics` reserves space and draws a
placeholder. The Flutter painter does not download or display the image.
