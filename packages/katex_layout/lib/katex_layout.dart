/// A pure-Dart port of KaTeX.
///
/// Parses LaTeX math into a backend-agnostic box tree ([BoxNode]) and
/// serializes it to SVG. No Flutter dependency.
///
/// See `PLAN.md` and `tickets/BOARD.md` at the repo root for status.
library;

import 'package:katex_layout/src/ast/parse_node.dart' show ParseNode;
import 'package:katex_layout/src/box/box_node.dart';
import 'package:katex_layout/src/build/build_expression.dart';
import 'package:katex_layout/src/build/katex_options.dart';
import 'package:katex_layout/src/parse/parse_tree.dart';
import 'package:katex_layout/src/svg/svg_serializer.dart';
import 'package:katex_layout/src/symbols/symbols.dart' show Group, Mode, Symbols;

// ---------------------------------------------------------------------------
// Public exports — the parse tree and box tree models, render options, and
// parse errors.
// ---------------------------------------------------------------------------

// The parse-node hierarchy is part of the public model: consumers build trees
// of these nodes by hand and hand them to renderNodesToBox (ADR-002). The
// parse-level KernNode/RuleNode are hidden because the box tree already exports
// box-level types with those names; the two are distinct kinds of node.
export 'package:katex_layout/src/ast/parse_node.dart' hide KernNode, RuleNode;
export 'package:katex_layout/src/box/box_node.dart';
export 'package:katex_layout/src/build/katex_options.dart' show KatexOptions;
// Font identity + per-glyph metrics types are part of the public box-tree model
// (GlyphNode carries a KatexFont / CharacterMetrics); export them so consumers
// like katex can read them without reaching into src/.
export 'package:katex_layout/src/font/font_metrics.dart'
    show CharacterMetrics, Mode;
export 'package:katex_layout/src/font/font_types.dart'
    show KatexFont, KatexFontFamily, KatexFontVariant;
export 'package:katex_layout/src/parse/parse_error.dart' show ParseError;
// Field types used by public ParseNode constructors (e.g. AtomNode.family and
// MclassNode.mclass), so callers never have to reach into src/.
export 'package:katex_layout/src/symbols/symbols.dart' show Group, MathClass;
// Text the KaTeX fonts have no glyphs for. A backend that can shape and measure
// text supplies a `TextRunMeasurer` via `KatexOptions.measureTextRun` so the
// space reserved for a `TextRunNode` matches what it paints.
export 'package:katex_layout/src/build/text_run.dart'
    show
        StyledTextRunMeasurer,
        TextRunMeasurer,
        TextRunMetrics,
        defaultTextRunMeasurer,
        isComplexScript,
        isRtl;
// Glyph outline paths (font units, y-up) keyed by font name → codepoint, plus
// the units-per-em they're authored at. Part of the public model so backends
// that render glyphs as filled paths (e.g. the SVG serializer, or an external
// consumer that paints outlines) don't need to reach into src/.
export 'package:katex_layout/src/svg/glyph_paths.g.dart'
    show katexGlyphPaths, katexGlyphUnitsPerEm;

/// Parses [tex] into a parse tree without building any boxes.
///
/// Runs lex + macro expansion + parse (via `parseTree`) and returns the
/// [ParseNode] tree. Use [renderNodesToBox] to turn it into a box tree; this
/// split lets callers construct or edit parse trees by hand without ever
/// building a LaTeX string (ADR-002 patch 2, ADR-004).
List<ParseNode> parseToNodes(String tex, {KatexOptions? options}) {
  final opts = options ?? const KatexOptions();
  return parseTree(tex, opts.toSettings());
}

/// Builds a box tree from an already-parsed [nodes] tree.
///
/// The inverse half of [parseToNodes]: runs the box-building phase
/// (`buildHTML`/`buildExpression`) over the given parse tree. The returned
/// node is the root of the box tree; its `height`/`depth`/`width` (in em)
/// describe the rendered extent.
///
/// Set [KatexOptions.maxWidth] (in em) to wrap a long expression onto several
/// lines; the root is then a [VList] of lines instead of a single row.
BoxNode renderNodesToBox(List<ParseNode> nodes, {KatexOptions? options}) {
  final opts = options ?? const KatexOptions();
  return buildHTML(nodes, opts.toOptions(), maxWidth: opts.maxWidth);
}

/// Renders [tex] to a [BoxNode] tree — the primary public API.
///
/// Runs the full pipeline: [parseToNodes] (lex + macro-expand + parse) →
/// [renderNodesToBox] (build the box tree). The returned node is the root of
/// the box tree; its `height`/`depth`/`width` (in em) describe the rendered
/// extent.
///
/// Set [KatexOptions.maxWidth] (in em) to wrap a long expression onto several
/// lines; the root is then a [VList] of lines instead of a single row.
BoxNode renderToBox(String tex, {KatexOptions? options}) =>
    renderNodesToBox(parseToNodes(tex, options: options), options: options);

/// Renders [tex] to a self-contained SVG string, built on [renderToBox] and the
/// box-tree SVG serializer (T-012).
///
/// [KatexOptions.fontSize] scales the em → user-unit mapping (1.0 maps to the
/// serializer's default font size).
String renderToSvg(String tex, {KatexOptions? options}) {
  final opts = options ?? const KatexOptions();
  final box = renderToBox(tex, options: opts);
  return serializeBox(box, fontSize: defaultFontSize * opts.fontSize);
}

/// Returns the [Group] of [symbol] in [mode], or `null` when [symbol] is not a known symbol in that mode.
///
/// This is the public way to look up a symbol's group without reaching into the generated symbol table.
Group? symbolGroup(Mode mode, String symbol) => Symbols.table[mode]?[symbol]?.group;

/// Returns the set of symbol names in [mode] whose [Group] is [group].
///
/// The returned set is unmodifiable, and is empty when [mode] has no symbols in [group].
Set<String> symbolsInGroup(Mode mode, Group group) {
  final table = Symbols.table[mode];
  if (table == null) return const <String>{};
  return Set<String>.unmodifiable(table.entries.where((entry) => entry.value.group == group).map((entry) => entry.key));
}
