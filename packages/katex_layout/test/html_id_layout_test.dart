// Acceptance test for ADR-002 §1: preserving \htmlId on the box tree.
//
// Wrapping every leaf atom in an id-carrying HtmlParseNode must not change the
// rendered layout: the root dimensions and the positions of every glyph stay
// identical (within 1e-6 em). Structural builders (frac, sqrt, supsub,
// left/right, big-op-with-limits) are left intact — they are not leaf atoms and
// wrapping them changes builder dispatch, which ADR-002 does not cover.
import 'package:katex_layout/src/box/box_node.dart' show FutureBoxNode;
import 'package:katex_layout/katex_layout.dart';
import 'package:katex_layout/src/build/build_expression.dart' show buildHTML;
import 'package:katex_layout/src/build/katex_options.dart'
    show KatexOptionsInternals;
import 'package:katex_layout/src/parse/parse_tree.dart' show parseTree;
import 'package:katex_layout/src/parse/settings.dart' show Settings;
import 'package:test/test.dart';

const _tol = 1e-6;

// (unwrapped tex, every-leaf-atom-wrapped tex, displayMode)
const List<(String, String, bool)> _gallery = [
  (r'x+y', r'\htmlId{a}{x}\htmlId{b}{+}\htmlId{c}{y}', false),
  (r'f^2', r'\htmlId{a}{f}^{\htmlId{b}{2}}', false),
  (r'x_i', r'\htmlId{a}{x}_{\htmlId{b}{i}}', false),
  (r'\frac{a}{b}', r'\frac{\htmlId{a}{a}}{\htmlId{b}{b}}', true),
  (r'\sqrt{x}', r'\sqrt{\htmlId{a}{x}}', false),
  (r'\int_0^1', r'\int_{\htmlId{a}{0}}^{\htmlId{b}{1}}', true),
  (
    r'\sum_{i=1}^n',
    r'\sum_{\htmlId{a}{i}\htmlId{b}{=}\htmlId{c}{1}}^{\htmlId{d}{n}}',
    true,
  ),
  (
    r'\left(\frac{a}{b}\right)',
    r'\left(\frac{\htmlId{a}{a}}{\htmlId{b}{b}}\right)',
    true,
  ),
];

// Renders a trusted TeX string (so \htmlId is honoured) through the same
// parse → build pipeline renderToBox uses.
BoxNode _renderTrusted(String tex, {required bool displayMode}) {
  final options = KatexOptions(displayMode: displayMode).toOptions();
  final tree = parseTree(tex, Settings(displayMode: displayMode, trust: true));
  return buildHTML(tree, options);
}

// Recursively asserts that the two trees have the same shape and the same
// dimensions (and, for scalar/leaf fields, the same values). Since HBoxNodes and
// SpanNodes lay their children out left-to-right and VLists apply their stored
// baseline shifts, equal structure + equal dimensions implies equal glyph
// positions; the explicit glyph-position check below makes that concrete.
void _expectSameBox(BoxNode expected, BoxNode actual, String path) {
  expect(actual.runtimeType, expected.runtimeType, reason: '$path: node type');
  expect(actual.width, closeTo(expected.width, _tol), reason: '$path: width');
  expect(
    actual.height,
    closeTo(expected.height, _tol),
    reason: '$path: height',
  );
  expect(actual.depth, closeTo(expected.depth, _tol), reason: '$path: depth');

  switch (expected) {
    case GlyphNode(
      :final codepoint,
      :final font,
      :final size,
      :final italic,
      :final skew,
    ):
      final a = actual as GlyphNode;
      expect(a.codepoint, codepoint, reason: '$path: glyph codepoint');
      expect(a.font, font, reason: '$path: glyph font');
      expect(a.size, closeTo(size, _tol), reason: '$path: glyph size');
      expect(a.italic, closeTo(italic, _tol), reason: '$path: glyph italic');
      expect(a.skew, closeTo(skew, _tol), reason: '$path: glyph skew');
    case KernNode():
      break; // width already checked
    case RuleNode(:final isDashed):
      expect(
        (actual as RuleNode).isDashed,
        isDashed,
        reason: '$path: dashed rule',
      );
    case HBoxNode(:final children):
      final a = actual as HBoxNode;
      expect(a.children.length, children.length, reason: '$path: child count');
      for (var i = 0; i < children.length; i++) {
        _expectSameBox(children[i], a.children[i], '$path/hbox[$i]');
      }
    case SpanNode(
      :final children,
      :final classes,
      :final color,
      :final sizeMultiplier,
    ):
      final a = actual as SpanNode;
      expect(a.classes, classes, reason: '$path: span classes');
      expect(a.color, color, reason: '$path: span color');
      expect(
        a.sizeMultiplier,
        closeTo(sizeMultiplier, _tol),
        reason: '$path: span sizeMultiplier',
      );
      expect(a.children.length, children.length, reason: '$path: child count');
      for (var i = 0; i < children.length; i++) {
        _expectSameBox(children[i], a.children[i], '$path/span[$i]');
      }
    case VListNode(:final children, :final positions):
      final a = actual as VListNode;
      expect(
        a.children.length,
        children.length,
        reason: '$path: vlist child count',
      );
      expect(
        a.positions.length,
        positions.length,
        reason: '$path: vlist position count',
      );
      for (var i = 0; i < positions.length; i++) {
        expect(
          a.positions[i].shift,
          closeTo(positions[i].shift, _tol),
          reason: '$path/vlist[$i] shift',
        );
        _expectSameBox(positions[i].box, a.positions[i].box, '$path/vlist[$i]');
      }
    case EncloseNode(:final notations, :final child):
      final a = actual as EncloseNode;
      expect(a.notations, notations, reason: '$path: enclose notations');
      _expectSameBox(child, a.child, '$path/enclose');
    case FutureBoxNode():
      break;
    case SvgPathNode(
      :final pathName,
      :final pathData,
      :final viewBoxWidth,
      :final viewBoxHeight,
      :final preserveAspectRatio,
    ):
      final a = actual as SvgPathNode;
      expect(a.pathName, pathName, reason: '$path: svg path name');
      expect(a.pathData, pathData, reason: '$path: svg path data');
      expect(
        a.viewBoxWidth,
        closeTo(viewBoxWidth, _tol),
        reason: '$path: svg viewBox width',
      );
      expect(
        a.viewBoxHeight,
        closeTo(viewBoxHeight, _tol),
        reason: '$path: svg viewBox height',
      );
      expect(
        a.preserveAspectRatio,
        preserveAspectRatio,
        reason: '$path: svg preserveAspectRatio',
      );
    case ImageNode(:final src, :final alt):
      final a = actual as ImageNode;
      expect(a.src, src, reason: '$path: image src');
      expect(a.alt, alt, reason: '$path: image alt');
    case TextRunNode(:final text, :final size, :final rtl):
      final a = actual as TextRunNode;
      expect(a.text, text, reason: '$path: text run text');
      expect(a.size, closeTo(size, _tol), reason: '$path: text run size');
      expect(a.rtl, rtl, reason: '$path: text run rtl');
  }
}

// Flattens the tree into (codepoint, font, x, baseline-y) glyph placements.
// x advances by each child's width inside horizontal groups; a VListNode's child
// baseline is shifted down by the VListPosition.shift.
List<(int, String, double, double)> _glyphPlacements(BoxNode root) {
  final out = <(int, String, double, double)>[];

  void walk(BoxNode node, double x, double y) {
    switch (node) {
      case GlyphNode(:final codepoint, :final font):
        out.add((codepoint, font.fontName, x, y));
      case HBoxNode(:final children):
        var cursor = x;
        for (final child in children) {
          walk(child, cursor, y);
          cursor += child.width;
        }
      case SpanNode(:final children):
        var cursor = x;
        for (final child in children) {
          walk(child, cursor, y);
          cursor += child.width;
        }
      case VListNode(:final positions):
        for (final p in positions) {
          walk(p.box, x, y + p.shift);
        }
      case EncloseNode(:final child):
        walk(child, x, y);
      case KernNode():
      case RuleNode():
      case SvgPathNode():
      case ImageNode():
      case TextRunNode():
      case FutureBoxNode():
        break;
    }
  }

  walk(root, 0, 0);
  return out;
}

// Layout-only equality: root dimensions + every glyph's position. Used for the
// no-id case, where the pre-patch behaviour returns a fragment (different tree
// shape) that is nevertheless layout-neutral.
void _expectSameLayout(BoxNode expected, BoxNode actual) {
  expect(actual.width, closeTo(expected.width, _tol), reason: 'root width');
  expect(actual.height, closeTo(expected.height, _tol), reason: 'root height');
  expect(actual.depth, closeTo(expected.depth, _tol), reason: 'root depth');

  final expectedGlyphs = _glyphPlacements(expected);
  final actualGlyphs = _glyphPlacements(actual);
  expect(actualGlyphs.length, expectedGlyphs.length, reason: 'glyph count');
  for (var i = 0; i < expectedGlyphs.length; i++) {
    final (codepoint, font, x, y) = expectedGlyphs[i];
    final (aCodepoint, aFont, aX, aY) = actualGlyphs[i];
    expect(aCodepoint, codepoint, reason: 'glyph[$i] codepoint');
    expect(aFont, font, reason: 'glyph[$i] font');
    expect(aX, closeTo(x, _tol), reason: 'glyph[$i] x');
    expect(aY, closeTo(y, _tol), reason: 'glyph[$i] y');
  }
}

void main() {
  group('ADR-002 §1: \\htmlId layout equality', () {
    for (final entry in _gallery) {
      final (plain, wrapped, displayMode) = entry;
      test('$plain has identical layout when its atoms carry ids', () {
        final bare = renderToBox(
          plain,
          options: KatexOptions(displayMode: displayMode),
        );
        final withIds = _renderTrusted(wrapped, displayMode: displayMode);

        // Root dimensions.
        expect(withIds.width, closeTo(bare.width, _tol), reason: 'root width');
        expect(
          withIds.height,
          closeTo(bare.height, _tol),
          reason: 'root height',
        );
        expect(withIds.depth, closeTo(bare.depth, _tol), reason: 'root depth');

        // Root dimensions + every glyph position (the ADR-002 criterion).
        // Braced single-atom scripts add a transparent OrdGroup wrapper, so the
        // two trees need not be structurally identical — only layout-identical.
        _expectSameLayout(bare, withIds);
      });
    }

    test('sourceId carries the htmlId and shows up in toString()', () {
      // A single wrapped atom keeps the exact same tree shape as the bare atom;
      // only sourceId is added.
      _expectSameBox(
        renderToBox('x', options: const KatexOptions()),
        _renderTrusted(r'\htmlId{ref-42}{x}', displayMode: false),
        'root',
      );
      final root = _renderTrusted(r'\htmlId{ref-42}{x}', displayMode: false);
      final spans = <SpanNode>[];
      void collect(BoxNode node) {
        if (node is SpanNode) {
          spans.add(node);
          for (final child in node.children) {
            collect(child);
          }
        } else if (node is HBoxNode) {
          for (final child in node.children) {
            collect(child);
          }
        } else if (node is VListNode) {
          for (final p in node.positions) {
            collect(p.box);
          }
        }
      }

      collect(root);
      final tagged = spans.where((s) => s.sourceId != null).toList();
      expect(tagged, hasLength(1), reason: 'exactly one sourceId-bearing span');
      expect(tagged.first.sourceId, 'ref-42');
      expect(tagged.first.toString(), contains('sourceId: ref-42'));
    });

    test('an HtmlNode without an id behaves exactly as before', () {
      // \htmlClass has attributes but no id: it must produce no sourceId and
      // keep the same layout as the bare expression.
      final bare = renderToBox('x', options: const KatexOptions());
      final classed = _renderTrusted(r'\htmlClass{c}{x}', displayMode: false);
      _expectSameLayout(bare, classed);
      expect(classed.toString(), isNot(contains('sourceId')));
    });
  });
}
