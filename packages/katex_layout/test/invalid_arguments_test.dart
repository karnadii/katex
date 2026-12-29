import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';

void main() {
  for (final source in [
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
      expect(renderToSvg(source, options: lenient), contains('<svg'));
    });
  }
}
