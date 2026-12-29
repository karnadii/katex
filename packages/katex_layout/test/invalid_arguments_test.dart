import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';

void main() {
  for (final source in [
    r'\genfrac{}{}{0pt}{9}{a}{b}',
    r'\genfrac{}{}{0pt}{x}{a}{b}',
    r'\genfrac{}{}{0pt}{10}{a}{b}',
    r'\newcommand{\zz}[1]{#2}\zz{x}',
  ]) {
    test('strict and lenient handling of $source', () {
      expect(() => renderToBox(source), throwsA(isA<KatexParseException>()));
      const lenient = KatexOptions(throwOnError: false);
      expect(renderToBox(source, options: lenient).width, greaterThan(0));
    });
  }
}
