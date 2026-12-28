import 'package:flutter/widgets.dart';
import 'package:katex_widgets/katex_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katex_layout/katex_layout.dart';
// The hidden type makes the switch below exhaustive without a `_` case.
// ignore: implementation_imports
import 'package:katex_layout/src/box/box_node.dart' show FutureBoxNode;

/// Does not compile when `katex_layout` has a new type of node. Add it here, to
/// `KatexBoxPainter` (`_paintNode` and `_collect`) and to
/// `countRevealableLeaves`, which ignore a type they do not know.
bool _isPainted(BoxNode node) => switch (node) {
  GlyphNode() || RuleNode() || SvgPathNode() || TextRunNode() => true,
  ImageNode() ||
  EncloseNode() ||
  HBoxNode() ||
  SpanNode() ||
  VListNode() => true,
  KernNode() || FutureBoxNode() => false,
};

void main() {
  test('every type of node is painted', () {
    final box = renderToBox(r'\fbox{x}');
    expect(_isPainted(box), isTrue);
    expect(KatexBoxPainter(box, fontSize: 20).size, isNot(Size.zero));
  });
}
