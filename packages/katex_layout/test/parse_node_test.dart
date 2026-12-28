// Constructs a few parse nodes and asserts their KaTeX `type` discriminant,
// mode, and children — mirroring shapes the MVP parser/builders will produce.
import 'package:katex_layout/src/ast/parse_node.dart';
import 'package:katex_layout/src/symbols/symbols.dart'
    show SymbolGroup, MathClass;
import 'package:katex_layout/src/types.dart';
import 'package:test/test.dart';

void main() {
  group('SymbolParseNode', () {
    test('mathord carries text/mode and exact type', () {
      const node = MathOrdParseNode(mode: ParseMode.math, text: 'x');
      expect(node.type, 'mathord');
      expect(node.mode, ParseMode.math);
      expect(node.text, 'x');
      expect(node.loc, isNull);
      expect(node, isA<SymbolParseNode>());
      expect(node, isA<ParseNode>());
    });

    test('atom carries family', () {
      const node = AtomParseNode(
        mode: ParseMode.math,
        text: '+',
        family: SymbolGroup.bin,
      );
      expect(node.type, 'atom');
      expect(node.family, SymbolGroup.bin);
    });

    test('token type strings match KaTeX exactly', () {
      expect(
        const AccentTokenParseNode(mode: ParseMode.math, text: '^').type,
        'accent-token',
      );
      expect(
        const OpTokenParseNode(mode: ParseMode.math, text: '∑').type,
        'op-token',
      );
      expect(
        const SpacingParseNode(mode: ParseMode.math, text: ' ').type,
        'spacing',
      );
      expect(
        const TextOrdParseNode(mode: ParseMode.text, text: '5').type,
        'textord',
      );
    });
  });

  group('ordgroup wrapping mathords', () {
    const group = OrdGroupParseNode(
      mode: ParseMode.math,
      body: [
        MathOrdParseNode(mode: ParseMode.math, text: 'a'),
        MathOrdParseNode(mode: ParseMode.math, text: 'b'),
      ],
    );

    test('type and mode', () {
      expect(group.type, 'ordgroup');
      expect(group.mode, ParseMode.math);
    });

    test('children', () {
      expect(group.body, hasLength(2));
      expect(group.body.every((n) => n.type == 'mathord'), isTrue);
      expect((group.body.first as MathOrdParseNode).text, 'a');
    });
  });

  group('supsub', () {
    const node = SupSubParseNode(
      mode: ParseMode.math,
      base: MathOrdParseNode(mode: ParseMode.math, text: 'x'),
      sup: MathOrdParseNode(mode: ParseMode.math, text: '2'),
    );

    test('type/mode and children', () {
      expect(node.type, 'supsub');
      expect(node.mode, ParseMode.math);
      expect((node.base! as MathOrdParseNode).text, 'x');
      expect((node.sup! as MathOrdParseNode).text, '2');
      expect(node.sub, isNull);
    });
  });

  group('genfrac', () {
    const node = GenfracParseNode(
      mode: ParseMode.math,
      numer: MathOrdParseNode(mode: ParseMode.math, text: 'a'),
      denom: MathOrdParseNode(mode: ParseMode.math, text: 'b'),
      hasBarLine: true,
      continued: false,
    );

    test('type/mode and numer/denom', () {
      expect(node.type, 'genfrac');
      expect(node.mode, ParseMode.math);
      expect(node.hasBarLine, isTrue);
      expect((node.numer as MathOrdParseNode).text, 'a');
      expect((node.denom as MathOrdParseNode).text, 'b');
      expect(node.leftDelim, isNull);
    });
  });

  group('mclass and Measurement reuse', () {
    test('mclass uses the shared MathClass enum', () {
      const node = MclassParseNode(
        mode: ParseMode.math,
        mclass: MathClass.mbin,
        body: [MathOrdParseNode(mode: ParseMode.math, text: '+')],
        isCharacterBox: true,
      );
      expect(node.type, 'mclass');
      expect(node.mclass, MathClass.mbin);
    });

    test('Measurement equality', () {
      expect(const Measurement(1, 'em'), const Measurement(1, 'em'));
      expect(const Measurement(1, 'em') == const Measurement(2, 'em'), isFalse);
    });
  });

  test('exhaustive switch on sealed hierarchy compiles', () {
    const ParseNode node = SqrtParseNode(
      mode: ParseMode.math,
      body: MathOrdParseNode(mode: ParseMode.math, text: 'x'),
    );
    final label = switch (node) {
      SqrtParseNode() => 'sqrt',
      SymbolParseNode() => 'symbol',
      OrdGroupParseNode() => 'ordgroup',
      SupSubParseNode() => 'supsub',
      GenfracParseNode() => 'genfrac',
      _ => 'other',
    };
    expect(label, 'sqrt');
  });
}
