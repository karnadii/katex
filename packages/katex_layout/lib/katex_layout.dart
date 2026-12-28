/// KaTeX in pure Dart: parses LaTeX math and lays it out, with no Flutter
/// dependency.
///
/// * [renderToSvg] returns a self-contained SVG.
/// * [renderToBox] returns the layout, a tree of [BoxNode]s, for a backend of
///   your own. The `katex_widgets` package paints it.
/// * [parseToNodes] and [renderNodesToBox] are the two halves of [renderToBox],
///   for tools that read or change the parse tree in between.
library;

import 'package:katex_layout/src/ast/parse_node.dart' show ParseNode;
import 'package:katex_layout/src/box/box_node.dart';
import 'package:katex_layout/src/build/build_expression.dart';
import 'package:katex_layout/src/build/katex_options.dart';
import 'package:katex_layout/src/parse/parse_error.dart';
import 'package:katex_layout/src/parse/parse_tree.dart';
import 'package:katex_layout/src/svg/svg_serializer.dart';
import 'package:katex_layout/src/symbols/symbols.dart'
    show Group, Mode, Symbols;

// The parse tree. Hidden are the nodes that only live while the parser runs.
export 'package:katex_layout/src/ast/parse_node.dart'
    hide
        ColorTokenNode,
        EnvironmentNode,
        FutureParseNode,
        InfixNode,
        InternalNode,
        LeftRightRightNode,
        RawNode,
        SizeNode,
        assertNodeType;
export 'package:katex_layout/src/box/box_node.dart' hide FutureBoxNode;
export 'package:katex_layout/src/build/katex_options.dart' show KatexOptions;
export 'package:katex_layout/src/build/policy.dart'
    show KatexStrict, KatexStrictDetails, KatexTrust, KatexTrustRequest;
// Text the KaTeX fonts have no glyphs for. A backend that can measure text
// passes a `TextRunMeasurer` as `KatexOptions.measureTextRun`, so the space
// reserved for a `TextRunNode` matches what it paints.
export 'package:katex_layout/src/build/text_run.dart'
    show
        StyledTextRunMeasurer,
        TextRunMeasurer,
        TextRunMetrics,
        defaultTextRunMeasurer,
        isComplexScript,
        isRtl;
export 'package:katex_layout/src/font/font_metrics.dart'
    show CharacterMetrics, Mode;
export 'package:katex_layout/src/font/font_types.dart'
    show KatexFont, KatexFontFamily, KatexFontVariant;
export 'package:katex_layout/src/parse/parse_error.dart' show ParseError;
export 'package:katex_layout/src/parse/source_location.dart'
    show SourceLocation;
// Glyph outlines by font name and code point, for a backend that fills paths
// instead of using the fonts.
export 'package:katex_layout/src/svg/glyph_paths.g.dart'
    show katexGlyphPaths, katexGlyphUnitsPerEm;
export 'package:katex_layout/src/symbols/symbols.dart' show Group, MathClass;

/// Parses [tex] into a parse tree, without laying it out.
///
/// Pass the tree on to [renderNodesToBox]. In between it can be read or changed,
/// or built by hand without any LaTeX.
///
/// Throws a [ParseError] if [tex] cannot be parsed, also with
/// [KatexOptions.throwOnError] set to `false`: that option only keeps unknown
/// commands from throwing here.
List<ParseNode> parseToNodes(String tex, {KatexOptions? options}) {
  final opts = options ?? const KatexOptions();
  return parseTree(tex, opts.toSettings());
}

/// Lays out an already-parsed [nodes] tree.
///
/// The `height`, `depth` and `width` of the returned root, in em, are the size of
/// the formula.
///
/// Set [KatexOptions.maxWidth] (in em) to wrap a long expression onto several
/// lines; the root is then a [VList] of lines instead of a single row.
BoxNode renderNodesToBox(List<ParseNode> nodes, {KatexOptions? options}) {
  final opts = options ?? const KatexOptions();
  return buildHTML(nodes, opts.toOptions(), maxWidth: opts.maxWidth);
}

/// Parses [tex] and lays it out.
///
/// [parseToNodes] followed by [renderNodesToBox], except that with
/// [KatexOptions.throwOnError] set to `false` it never throws a [ParseError]: if
/// [tex] cannot be parsed, the result shows the source in red.
BoxNode renderToBox(String tex, {KatexOptions? options}) {
  final opts = options ?? const KatexOptions();
  try {
    return renderNodesToBox(parseToNodes(tex, options: opts), options: opts);
  } on ParseError {
    if (opts.throwOnError) rethrow;
    final color = opts.toSettings().errorColor;
    return renderNodesToBox(errorTree(tex, color), options: opts);
  }
}

/// Renders [tex] to a self-contained SVG, with the fonts it needs embedded.
///
/// [KatexOptions.fontSize] scales the drawing. Invalid input is treated as in
/// [renderToBox].
String renderToSvg(String tex, {KatexOptions? options}) {
  final opts = options ?? const KatexOptions();
  final box = renderToBox(tex, options: opts);
  return serializeBox(box, fontSize: defaultFontSize * opts.fontSize);
}

/// The [Group] of [symbol] in [mode], or `null` if KaTeX does not know it there.
Group? symbolGroup(Mode mode, String symbol) =>
    Symbols.table[mode]?[symbol]?.group;

/// The names of all symbols of [mode] that are in [group]. Unmodifiable.
Set<String> symbolsInGroup(Mode mode, Group group) => Set<String>.unmodifiable({
  for (final MapEntry(:key, :value)
      in (Symbols.table[mode] ?? const {}).entries)
    if (value.group == group) key,
});
