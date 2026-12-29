import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';

void main() {
  test('nested dimensions match the KaTeX 0.17 reference in em', () {
    for (final entry in {
      r'e^{\frac{a}{b}}': 0.847,
      r'x^{y^{z^w}}': 1.082,
      r'\Huge\sqrt{\frac ab}': 2.904,
      r'\tiny\begin{matrix}a\\b\end{matrix}': 0.725,
    }.entries) {
      expect(renderToBox(entry.key).height, closeTo(entry.value, 0.001));
    }
  });

  test('explicit line breaks survive color declarations', () {
    final plain = renderToBox(r'a\\b');
    final colored = renderToBox(r'\color{blue}a\\b');
    expect(colored.depth, plain.depth);
    expect(colored.width, plain.width);
  });

  test('expanding argument duplication stops before exhausting memory', () {
    const tex = r'\def\a#1{\a{#1#1}}\a x';
    expect(() => renderToBox(tex), throwsA(isA<KatexParseException>()));
    const options = KatexOptions(throwOnError: false);
    expect(renderToBox(tex, options: options).width, greaterThan(0));
  });

  test('size parsing consumes the entire argument', () {
    for (final tex in [r'\rule{1emgarbage}{1em}', r'\rule{a1em}{1em}']) {
      expect(() => renderToBox(tex), throwsA(isA<KatexParseException>()));
    }
  });

  test('operator spacing survives color boundaries', () {
    final width = renderToBox('a+b').width;
    expect(renderToBox(r'a\textcolor{red}{+}b').width, closeTo(width, 1e-8));
    expect(renderToBox(r'\textcolor{red}{a+}b').width, closeTo(width, 1e-8));
  });

  test('style declarations preserve wrapping opportunities', () {
    const options = KatexOptions(maxWidth: 4);
    const tex = 'a+b+c+d=e+f';
    final width = renderToBox(tex, options: options).width;
    for (final prefix in [r'\color{red}', r'\displaystyle ']) {
      expect(renderToBox('$prefix$tex', options: options).width, width);
    }
  });

  test('raised and lowered rules have the expected baseline', () {
    final down = renderToBox(r'\rule[-1em]{1em}{2em}');
    expect(down.height, 1);
    expect(down.depth, 1);
    expect(renderToBox(r'\rule[1em]{1em}{2em}').height, 3);
  });

  test('smash and horizontal phantoms suppress vertical extent', () {
    for (final tex in [r'\smash{\frac ab}', r'\hphantom{\frac ab}']) {
      final box = renderToBox(tex);
      expect(box.width, greaterThan(0));
      expect(box.height, 0);
      expect(box.depth, 0);
    }
    expect(renderToBox(r'\smash[t]{\frac ab}').depth, greaterThan(0));
    expect(renderToBox(r'\smash[b]{\frac ab}').height, greaterThan(0));
  });
}
