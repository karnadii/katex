/// KaTeX in pure Dart: parses LaTeX math and lays it out, with no Flutter
/// dependency.
///
/// * [renderToSvg] returns a self-contained SVG.
/// * [renderToBox] returns the layout, a tree of [BoxNode]s, for a backend of
///   your own. The `katex_widgets` package paints it.
/// * [parseToNodes] and [renderNodesToBox] are the two halves of [renderToBox],
///   for tools that read or change the parse tree in between.
library;

import 'package:katex_layout/src/ast/parse_node.dart'
    show ParseNode, TagParseNode;
import 'package:katex_layout/src/box/box_node.dart';
import 'package:katex_layout/src/build/build_expression.dart';
import 'package:katex_layout/src/build/katex_options.dart';
import 'package:katex_layout/src/font/font_types.dart' show KatexFont;
import 'package:katex_layout/src/parse/parse_error.dart';
import 'package:katex_layout/src/parse/parse_tree.dart';
import 'package:katex_layout/src/svg/glyph_paths.g.dart' show katexGlyphPaths;
import 'package:katex_layout/src/svg/svg_serializer.dart';
import 'package:katex_layout/src/symbols/symbols.dart'
    show SymbolGroup, ParseMode, Symbols;

// The parse tree. Hidden are the nodes that only live while the parser runs.
export 'package:katex_layout/src/ast/parse_node.dart'
    hide
        ColorTokenParseNode,
        EnvironmentParseNode,
        FutureParseNode,
        InfixParseNode,
        InternalParseNode,
        LeftRightRightParseNode,
        RawParseNode,
        SizeParseNode,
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
        TextRunMeasurer,
        TextRunMetrics,
        TextRunRequest,
        defaultTextRunMeasurer,
        isComplexScript,
        isRtl;
export 'package:katex_layout/src/font/font_metrics.dart'
    show CharacterMetrics, ParseMode;
export 'package:katex_layout/src/font/font_types.dart'
    show KatexFont, KatexFontFamily, KatexFontVariant;
export 'package:katex_layout/src/parse/parse_error.dart'
    show KatexParseException;
export 'package:katex_layout/src/parse/source_location.dart'
    show SourceLocation;
export 'package:katex_layout/src/svg/glyph_paths.g.dart'
    show katexGlyphUnitsPerEm;
export 'package:katex_layout/src/symbols/symbols.dart'
    show SymbolGroup, MathClass;

/// Parses [tex] into a parse tree, without laying it out.
///
/// Pass the tree on to [renderNodesToBox]. In between it can be read or changed,
/// or built by hand without any LaTeX.
///
/// Throws a [KatexParseException] if [tex] cannot be parsed, also with
/// [KatexOptions.throwOnError] set to `false`: that option only keeps unknown
/// commands from throwing here.
List<ParseNode> parseToNodes(
  String tex, {
  KatexOptions options = const KatexOptions(),
}) {
  return parseTree(tex, options.toSettings());
}

/// Lays out an already-parsed [nodes] tree.
///
/// The `height`, `depth` and `width` of the returned root, in em, are the size of
/// the formula.
///
/// Set [KatexOptions.maxWidth] (in em) to wrap a long expression onto several
/// lines; the root [SpanNode] then contains a [VListNode] of lines.
BoxNode renderNodesToBox(
  List<ParseNode> nodes, {
  KatexOptions options = const KatexOptions(),
}) {
  final layout = options.toOptions();
  if (nodes case [final TagParseNode tagged]) {
    final tag = buildHTML(tagged.tag, layout);
    const gap = KernNode(1);
    final available = options.maxWidth - tag.width - gap.width;
    final body = buildHTML(
      tagged.body,
      layout,
      maxWidth: available > 0 ? available : options.maxWidth,
    );
    final label = SpanNode([tag], classes: const ['tag']);
    return SpanNode(
      options.leqno ? [label, gap, body] : [body, gap, label],
      classes: const ['katex-html'],
    );
  }
  return buildHTML(nodes, layout, maxWidth: options.maxWidth);
}

/// Parses [tex] and lays it out.
///
/// [parseToNodes] followed by [renderNodesToBox], except that with
/// [KatexOptions.throwOnError] set to `false` it never throws a [KatexParseException]: if
/// [tex] cannot be parsed, the result shows the source in red.
BoxNode renderToBox(String tex, {KatexOptions options = const KatexOptions()}) {
  try {
    return renderNodesToBox(
      parseToNodes(tex, options: options),
      options: options,
    );
  } on KatexParseException {
    if (options.throwOnError) rethrow;
    final color = options.toSettings().errorColor;
    return renderNodesToBox(errorTree(tex, color), options: options);
  }
}

/// Renders [tex] to SVG with embedded fonts. Trusted images use external URLs.
///
/// [KatexOptions.fontSize] scales the drawing. Invalid input is treated as in
/// [renderToBox].
String renderToSvg(String tex, {KatexOptions options = const KatexOptions()}) {
  final box = renderToBox(tex, options: options);
  try {
    return serializeBox(box, fontSize: defaultFontSize * options.fontSize);
  } on KatexParseException {
    if (options.throwOnError) rethrow;
    final nodes = errorTree(tex, options.toSettings().errorColor);
    return serializeBox(renderNodesToBox(nodes, options: options));
  }
}

/// The outline of [codepoint] in [font] as SVG path data, or `null` if the font
/// does not have it.
///
/// For a backend that fills paths instead of using the fonts. The path is in
/// font units, [katexGlyphUnitsPerEm] to an em, with the y axis pointing up.
String? katexGlyphPath(KatexFont font, int codepoint) =>
    katexGlyphPaths[font.fontName]?[codepoint];

/// The [SymbolGroup] of [symbol] in [mode], or `null` if KaTeX does not know it there.
SymbolGroup? symbolGroup(ParseMode mode, String symbol) =>
    Symbols.table[mode]?[symbol]?.group;

/// The names of all symbols of [mode] that are in [group]. Unmodifiable.
Set<String> symbolsInGroup(ParseMode mode, SymbolGroup group) =>
    Set<String>.unmodifiable({
      for (final MapEntry(:key, :value)
          in (Symbols.table[mode] ?? const {}).entries)
        if (value.group == group) key,
    });
