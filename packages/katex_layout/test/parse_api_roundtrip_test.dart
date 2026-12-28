import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';

/// Checks that the two halves of the public parse API compose back into the
/// existing [renderToBox] pipeline (ADR-002 patch 2).
void main() {
  test(
    'parseToNodes feeds renderNodesToBox with the same result as renderToBox',
    () {
      const tex = r'\frac{a}{b}';
      final nodes = parseToNodes(tex);
      expect(nodes, hasLength(1));
      expect(nodes.single, isA<GenfracParseNode>());

      final fromNodes = renderNodesToBox(nodes);
      final direct = renderToBox(tex);
      expect(fromNodes.width, closeTo(direct.width, 1e-9));
      expect(fromNodes.height, closeTo(direct.height, 1e-9));
      expect(fromNodes.depth, closeTo(direct.depth, 1e-9));
    },
  );
}
