import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';

/// The text of [box] in reading order, with the colour it is drawn in.
List<(String, String?)> _drawn(BoxNode box, [String? color]) => switch (box) {
  GlyphNode(:final text) => [(text, color)],
  TextRunNode(:final text) => [(text, color)],
  HBoxNode(:final children) => [for (final c in children) ..._drawn(c, color)],
  SpanNode(:final children) => [
    for (final c in children) ..._drawn(c, box.color ?? color),
  ],
  VListNode(:final positions) => [
    for (final p in positions) ..._drawn(p.box, color),
  ],
  EncloseNode(:final child) => _drawn(child, color),
  _ => const [],
};

String _text(BoxNode box) => _drawn(box).map((d) => d.$1).join();

void main() {
  group('throwOnError', () {
    const lenient = KatexOptions(throwOnError: false);

    test('true throws a ParseError from every entry point', () {
      for (final render in [parseToNodes, renderToBox, renderToSvg]) {
        expect(() => render(r'\frac{a}'), throwsA(isA<KatexParseException>()));
      }
    });

    test('false shows source that cannot be parsed, in red', () {
      final drawn = _drawn(renderToBox('\\frac{a}\n b_', options: lenient));
      expect(drawn.map((d) => d.$1).join(), contains(r'\frac{a}'));
      expect(drawn.map((d) => d.$2).toSet(), {'#cc0000'});
      expect(renderToSvg(r'\frac{a}', options: lenient), contains('#cc0000'));
    });

    test('false shows text of every script in the error', () {
      expect(
        _text(renderToBox('{สวัสดี 😀', options: lenient)),
        contains('😀'),
      );
    });

    test('false accepts any broken input', () {
      for (final tex in ['{', '}', r'\', '^', '&', '#', r'$', '%', '_{', '']) {
        expect(() => renderToBox(tex, options: lenient), returnsNormally);
      }
    });

    test('false still throws from parseToNodes, which has no tree', () {
      expect(
        () => parseToNodes(r'\frac{a}', options: lenient),
        throwsA(isA<KatexParseException>()),
      );
    });

    test('false keeps the rest of a formula with an unknown command', () {
      expect(_text(renderToBox(r'x\nope', options: lenient)), startsWith('x'));
    });
  });

  group('strict', () {
    // `é` in math mode is accepted by KaTeX and rejected by LaTeX.
    const tex = 'é';

    test('ignore is the default', () {
      expect(const KatexOptions().strict, KatexStrict.ignore);
      expect(() => renderToBox(tex), returnsNormally);
    });

    test('error rejects the input', () {
      expect(
        () => renderToBox(
          tex,
          options: const KatexOptions(strict: KatexStrict.error),
        ),
        throwsA(isA<KatexParseException>()),
      );
    });

    test('when decides with the code and the position', () {
      final seen = <KatexStrictDetails>[];
      final strict = KatexStrict.when((details) {
        seen.add(details);
        return KatexStrict.ignore;
      });
      renderToBox('a$tex', options: KatexOptions(strict: strict));
      expect(seen.first.code, 'unicodeTextInMathMode');
      expect(seen.first.message, isNotEmpty);
    });

    test('when can reject', () {
      final strict = KatexStrict.when((_) => KatexStrict.error);
      expect(
        () => renderToBox(tex, options: KatexOptions(strict: strict)),
        throwsA(isA<KatexParseException>()),
      );
    });

    test('compares by value', () {
      KatexStrict decide(KatexStrictDetails _) => KatexStrict.warn;
      expect(KatexStrict.when(decide), KatexStrict.when(decide));
      expect(KatexStrict.warn, isNot(KatexStrict.error));
    });
  });

  group('trust', () {
    const tex = r'\href{https://example.com}{x}';

    bool isShown(String tex, KatexTrust trust) => !_text(
      renderToBox(tex, options: KatexOptions(trust: trust)),
    ).contains(r'\');

    test('nothing is trusted by default', () {
      expect(isShown(tex, const KatexOptions().trust), isFalse);
      expect(isShown(tex, KatexTrust.all), isTrue);
    });

    test('when sees the command, the address and the protocol', () {
      final seen = <KatexTrustRequest>[];
      final trust = KatexTrust.when((request) {
        seen.add(request);
        return request.protocol == 'https';
      });
      expect(isShown(tex, trust), isTrue);
      expect(isShown(r'\href{http://example.com}{x}', trust), isFalse);
      expect(seen.first.command, r'\href');
      expect(seen.first.url, 'https://example.com');
    });

    test('when sees the attributes of the html commands', () {
      final seen = <KatexTrustRequest>[];
      final trust = KatexTrust.when((request) {
        seen.add(request);
        return true;
      });
      renderToBox(
        r'\htmlId{a}{x}\htmlData{b=1}{y}',
        options: KatexOptions(trust: trust),
      );
      expect(seen.map((r) => r.attributes), [
        {'id': 'a'},
        {'data-b': '1'},
      ]);
    });
  });

  test('kern and rule nodes can be built by hand', () {
    final nodes = [
      const MathOrdParseNode(mode: ParseMode.math, text: 'a'),
      const KernParseNode(
        mode: ParseMode.math,
        dimension: Measurement(1, 'em'),
      ),
      const RuleParseNode(
        mode: ParseMode.math,
        width: Measurement(1, 'em'),
        height: Measurement(1, 'em'),
      ),
    ];
    final box = renderNodesToBox(nodes);
    final letter = renderNodesToBox(nodes.sublist(0, 1));
    expect(box.width, closeTo(letter.width + 2, 1e-9));
  });

  test('a location names its source', () {
    final node = parseToNodes('ab').last;
    expect(node.loc!.input.substring(node.loc!.start, node.loc!.end), 'b');
  });

  test('macros are plain LaTeX', () {
    final options = KatexOptions(macros: {r'\two': '#1#1'});
    expect(_text(renderToBox(r'\two{x}', options: options)), 'xx');
  });
}
