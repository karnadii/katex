import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

void main() {
  const strict = KatexOptions(displayMode: true);
  final lenient = strict.copyWith(throwOnError: false);
  for (final input in [
    r'\begin{CD}A@\end{CD}',
    r'\begin{CD}A\\B\end{CD}',
    r'\genfrac{┌}{}{}{}{x}{y}',
    '${'{' * 2000}x${'}' * 2000}',
    '${r'\sqrt{' * 2000}x${'}' * 2000}',
  ]) {
    test('invalid input is recoverable: ${input.substring(0, 16)}', () {
      expect(
        () => renderToBox(input, options: strict),
        throwsA(isA<KatexParseException>()),
      );
      expect(renderToBox(input, options: lenient).width, greaterThan(0));
    });
  }

  test('ordinary nested expressions still render', () {
    expect(renderToBox('${'{' * 127}x${'}' * 127}').width, greaterThan(0));
  });

  test('unprintable input cannot invalidate SVG', () {
    for (final c in ['\x00', '\x01', '\ufffe', '\uffff']) {
      final svg = renderToSvg('a${c}b', options: lenient);
      expect(svg, isNot(contains(c)));
      expect(XmlDocument.parse(svg).rootElement.name.local, 'svg');
    }
  });

  test('verb preserves unsupported characters', () {
    for (final c in ['😀', 'ب']) {
      expect(renderToSvg('\\verb|a${c}b|'), contains(c));
    }
  });
}
