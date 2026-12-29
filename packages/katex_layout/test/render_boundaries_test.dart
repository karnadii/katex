import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

void main() {
  test('marks are measured with the character they modify', () {
    for (final cluster in ['1️⃣', 'a⃝']) {
      final runs = <String>[];
      final options = KatexOptions(
        measureTextRun: (request) {
          runs.add(request.text);
          return defaultTextRunMeasurer(request);
        },
      );
      renderToBox('\\text{$cluster}', options: options);
      expect(runs, contains(cluster));
    }
  });

  test('a left tag reserves room beside wrapped math', () {
    const options = KatexOptions(displayMode: true, maxWidth: 6, leqno: true);
    final box = renderToBox(r'a+b+c+d=e\tag{1}', options: options) as SpanNode;
    expect((box.children.first as SpanNode).classes, contains('tag'));
    expect(box.depth, greaterThan(0.5));
  });

  const strict = KatexOptions(displayMode: true);
  final lenient = strict.copyWith(throwOnError: false);
  test('accent and macro lookahead recursion have independent limits', () {
    for (final tex in ['x${'\u0301' * 129}', r'\dots ' * 130]) {
      expect(() => renderToBox(tex), throwsA(isA<KatexParseException>()));
      expect(renderToBox(tex, options: lenient).width, greaterThan(0));
    }
  });

  test('smash keeps fraction ink inside the SVG viewport', () {
    String? height(String tex) =>
        XmlDocument.parse(renderToSvg(tex)).rootElement.getAttribute('height');
    expect(height(r'\smash{\frac ab}'), height(r'\frac ab'));
  });

  test('absolute dimensions and colored size declarations preserve scale', () {
    for (final prefix in [r'\Huge', r'\tiny']) {
      expect(
        renderToBox(
          '$prefix'
          r'\rule{10pt}{10pt}',
        ).width,
        1,
      );
      final tex = '$prefix a+b';
      expect(renderToBox(r'\color{red}' + tex).width, renderToBox(tex).width);
    }
  });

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
