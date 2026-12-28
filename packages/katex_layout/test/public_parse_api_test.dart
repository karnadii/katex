import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';

/// Tests for the public parse-tree API (ADR-002 patch 2).
///
/// These tests deliberately build their input by hand — not a single LaTeX
/// string is involved — so they only compile and pass once [ParseNode], its
/// subclasses, and [renderNodesToBox] are public.
void main() {
  katexOptionsValueTests();
  group('public parse-tree API', () {
    test('renderNodesToBox renders a hand-constructed symbol (no LaTeX)', () {
      final nodes = <ParseNode>[
        const MathOrdParseNode(mode: ParseMode.math, text: 'x'),
      ];

      final box = renderNodesToBox(nodes);

      expect(box, isA<SpanNode>());
      final root = box as SpanNode;
      expect(root.classes, contains('katex-html'));
      expect(root.children, hasLength(1));

      final atom = root.children.single;
      expect(atom, isA<SpanNode>());
      final atomSpan = atom as SpanNode;
      expect(atomSpan.classes, contains('mord'));
      expect(atomSpan.children, hasLength(1));

      final glyph = atomSpan.children.single;
      expect(glyph, isA<GlyphNode>());
      expect((glyph as GlyphNode).codepoint, 'x'.codeUnitAt(0));
      expect(glyph.width, greaterThan(0));
      expect(root.width, closeTo(glyph.width, 1e-9));
      expect(root.height, closeTo(glyph.height, 1e-9));
    });

    test('renderNodesToBox renders a hand-constructed fraction (no LaTeX)', () {
      ParseNode letter(String text) =>
          MathOrdParseNode(mode: ParseMode.math, text: text);
      final nodes = <ParseNode>[
        GenfracParseNode(
          mode: ParseMode.math,
          numer: OrdGroupParseNode(mode: ParseMode.math, body: [letter('a')]),
          denom: OrdGroupParseNode(mode: ParseMode.math, body: [letter('b')]),
          hasBarLine: true,
          continued: false,
        ),
      ];

      final box = renderNodesToBox(nodes);

      expect(box, isA<SpanNode>());
      final root = box as SpanNode;
      expect(root.classes, contains('katex-html'));

      // Walk the whole box tree to find the fraction's distinctive nodes.
      final visited = <BoxNode>[];
      void visit(BoxNode node) {
        visited.add(node);
        if (node is HBoxNode) {
          for (final child in node.children) {
            visit(child);
          }
        } else if (node is SpanNode) {
          for (final child in node.children) {
            visit(child);
          }
        } else if (node is VListNode) {
          for (final child in node.children) {
            final elem = child.elem;
            if (elem != null) {
              visit(elem);
            }
          }
        }
      }

      visit(root);

      expect(visited.whereType<VListNode>(), hasLength(1));
      final rules = visited.whereType<RuleNode>().toList();
      expect(rules, hasLength(1));
      expect(rules.single.height, greaterThan(0));
      final glyphs = visited.whereType<GlyphNode>().map((g) => g.text).toList();
      expect(glyphs, containsAll(<String>['a', 'b']));
      expect(root.width, greaterThan(0));
      // A fraction reaches further above the baseline than below it.
      expect(root.height, greaterThan(root.depth));
    });
  });
}

void katexOptionsValueTests() {
  group('KatexOptions value semantics', () {
    test('equal fields compare equal and hash alike', () {
      const a = KatexOptions(displayMode: true, maxWidth: 12);
      const b = KatexOptions(displayMode: true, maxWidth: 12);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('macros compare by content', () {
      final a = KatexOptions(macros: {r'\x': '1'});
      final b = KatexOptions(macros: {r'\x': '1'});
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(KatexOptions(macros: {r'\x': '2'})));
    });

    test('every field participates in equality', () {
      const base = KatexOptions();
      final variants = <KatexOptions>[
        base.copyWith(displayMode: true),
        base.copyWith(fontSize: 2),
        base.copyWith(color: '#fff'),
        base.copyWith(macros: {r'\x': '1'}),
        base.copyWith(throwOnError: false),
        base.copyWith(strict: KatexStrict.error),
        base.copyWith(minRuleThickness: 0.1),
        base.copyWith(maxSize: 3),
        base.copyWith(measureTextRun: (run) => defaultTextRunMeasurer(run)),
        base.copyWith(maxWidth: 4),
        base.copyWith(startingEquationNumber: 2),
        base.copyWith(leqno: true),
        base.copyWith(trust: KatexTrust.all),
      ];
      for (final variant in variants) {
        expect(variant, isNot(base));
      }
    });

    test('macros hash does not depend on insertion order', () {
      final a = KatexOptions(macros: {r'\a': '1', r'\b': '2'});
      final b = KatexOptions(macros: {r'\b': '2', r'\a': '1'});
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('copyWith replaces only the named fields', () {
      const base = KatexOptions(displayMode: true);
      final next = base.copyWith(maxWidth: 5);
      expect(next.displayMode, isTrue);
      expect(next.maxWidth, 5);
      expect(base.maxWidth, double.infinity);
    });
  });
}
