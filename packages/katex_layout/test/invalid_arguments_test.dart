import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';

void main() {
  test('empty dashed separators do not emit zero-width strokes', () {
    final svg = renderToSvg(r'x+\begin{matrix}\hdashline\end{matrix}');
    expect(svg, isNot(contains('stroke-dasharray')));
  });

  test('maxSize caps converted dimensions of rules and trusted images', () {
    const options = KatexOptions(maxSize: 2, trust: KatexTrust.all);
    for (final source in [
      r'\rule{12em}{5em}',
      r'\includegraphics[width=12em,height=5em]{foo}',
    ]) {
      final box = renderToBox(source, options: options);
      expect(box.width, 2);
      expect(box.height, 2);
    }
  });

  for (final source in [
    r'\def\arraystretch{NaN}\begin{matrix}x\end{matrix}',
    r'\def\arraystretch{NaN}\begin{pmatrix}x\end{pmatrix}',
    r'\def\arraystretch{1e307}\begin{matrix}x\end{matrix}',
    r'\rule{' + '9' * 308 + r'em}{1em}',
    r'\rule{' + '9' * 320 + r'em}{1em}',
    r'\genfrac{}{}{0pt}{9}{a}{b}',
    r'\genfrac{}{}{0pt}{x}{a}{b}',
    r'\genfrac{}{}{0pt}{10}{a}{b}',
    r'\newcommand{\zz}[1]{#2}\zz{x}',
    r'\begin{alignedat}{}a&=b\end{alignedat}',
    r'\begin{alignedat}{1.5}a&=b\end{alignedat}',
    r'\begin{alignedat}{999999999}a&=b\end{alignedat}',
    r'\includegraphics[width=- 2]{foo}',
    r'\newcommand{\zz}[99999999999999999999]{a}',
  ]) {
    test('strict and lenient handling of $source', () {
      expect(() => renderToBox(source), throwsA(isA<KatexParseException>()));
      expect(() => renderToSvg(source), throwsA(isA<KatexParseException>()));
      const lenient = KatexOptions(throwOnError: false);
      expect(renderToBox(source, options: lenient).width, greaterThan(0));
      final svg = renderToSvg(source, options: lenient);
      expect(svg, contains('<svg'));
      expect(svg, isNot(contains('Infinity')));
      expect(svg, isNot(contains('NaN')));
    });
  }
}
