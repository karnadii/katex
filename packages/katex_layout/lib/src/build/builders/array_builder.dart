/// Builder for `array` (matrix/pmatrix/bmatrix/aligned/cases/…), ported from
/// KaTeX `environments/array.ts` (htmlBuilder). Produces a column-major vlist
/// layout; the enclosing delimiters for pmatrix/bmatrix and the cases brace are
/// added by the parser as a wrapping `leftright` node, so this builder only
/// lays out the table body.
library;

import 'dart:math' as math;

import 'package:katex_layout/src/ast/parse_node.dart';
import 'package:katex_layout/src/box/box_node.dart';
import 'package:katex_layout/src/build/build_common.dart';
import 'package:katex_layout/src/build/build_expression.dart';
import 'package:katex_layout/src/build/builders/units.dart';
import 'package:katex_layout/src/build/options.dart';
import 'package:katex_layout/src/build/style.dart';
import 'package:katex_layout/src/symbols/symbols.dart';

/// Registers the array builder into [registry].
void registerArrayBuilder(Map<String, GroupBuilder> registry) {
  registry['array'] = (node, options) =>
      _buildArray(node as ArrayParseNode, options);
}

class _Outrow {
  _Outrow(this.cells);
  final List<BoxNode?> cells;
  double height = 0;
  double depth = 0;
  double pos = 0;
}

/// A horizontal rule (`\hline`/`\hdashline`) at a given vertical [pos] (em from
/// the top of the array). [isDashed] selects `\hdashline`.
class _HLine {
  _HLine(this.pos, {required this.isDashed});
  final double pos;
  final bool isDashed;
}

BoxNode _buildArray(ArrayParseNode group, Options options) {
  final nr = group.body.length;
  final hLinesBeforeRow = group.hLinesBeforeRow;
  var nc = 0;
  final body = <_Outrow>[];
  final hlines = <_HLine>[];

  // From LaTeX \showthe\arrayrulewidth (= 0.04 em), floored at the user's
  // minRuleThickness override. Mirrors KaTeX's `ruleThickness`.
  final arrayRuleWidth = options.fontMetrics()['arrayRuleWidth'];
  final ruleThickness = options.floorRuleThickness(arrayRuleWidth);

  final pt = options.sizeMultiplier / options.fontMetrics().ptPerEm;
  var arraycolsep = 5 * pt;
  if (group.colSeparationType == ColumnSeparationType.small) {
    final localMultiplier = options.havingStyle(Style.SCRIPT).sizeMultiplier;
    arraycolsep = 0.2778 * localMultiplier;
  }

  // CD rows are spaced 3ex apart (KaTeX array.ts), not the 12pt of
  // ordinary arrays.
  final baselineskip = group.colSeparationType == ColumnSeparationType.cd
      ? calculateSize(const Measurement(3, 'ex'), options)
      : 12 * pt;
  final jot = 3 * pt;
  final arrayskip = group.arraystretch * baselineskip;
  final arstrutHeight = 0.7 * arrayskip;
  final arstrutDepth = 0.3 * arrayskip;

  var totalHeight = 0.0;

  // Records the position(s) of \hline(s) sitting in a gap between rows (or at
  // the top/bottom edge). KaTeX adds 0.25em between consecutive rules so a
  // \hline\hline draws as a visible double line. Mirrors `setHLinePos`.
  void setHLinePos(List<bool> hlinesInGap) {
    for (var i = 0; i < hlinesInGap.length; i++) {
      if (i > 0) {
        totalHeight += 0.25;
      }
      hlines.add(_HLine(totalHeight, isDashed: hlinesInGap[i]));
    }
  }

  // \hline(s) at the very top of the array.
  if (hLinesBeforeRow.isNotEmpty) {
    setHLinePos(hLinesBeforeRow[0]);
  }

  for (var r = 0; r < nr; r++) {
    final inrow = group.body[r];
    var height = arstrutHeight;
    var depth = arstrutDepth;
    if (nc < inrow.length) {
      nc = inrow.length;
    }
    final outrow = _Outrow(List<BoxNode?>.filled(inrow.length, null));
    for (var c = 0; c < inrow.length; c++) {
      final elt = buildGroup(inrow[c], options);
      depth = math.max(depth, elt.depth);
      height = math.max(height, elt.height);
      outrow.cells[c] = elt;
    }

    final rowGap = r < group.rowGaps.length ? group.rowGaps[r] : null;
    var gap = 0.0;
    if (rowGap != null) {
      gap = calculateSize(rowGap, options);
      if (gap > 0) {
        gap += arstrutDepth;
        if (depth < gap) {
          depth = gap;
        }
        gap = 0;
      }
    }
    if ((group.addJot ?? false) && r < nr - 1) {
      depth += jot;
    }

    outrow
      ..height = height
      ..depth = depth;
    totalHeight += height;
    outrow.pos = totalHeight;
    totalHeight += depth + gap;
    body.add(outrow);

    // \hline(s) following this row, if any.
    if (r + 1 < hLinesBeforeRow.length) {
      setHLinePos(hLinesBeforeRow[r + 1]);
    }
  }

  final offset =
      totalHeight / 2 +
      options.fontMetrics().axisHeight * options.sizeMultiplier;
  final colDescriptions = group.cols ?? const <AlignSpec>[];
  final cols = <BoxNode>[];

  var c = 0;
  var colDescrNum = 0;
  while (c < nc || colDescrNum < colDescriptions.length) {
    var colDescr = colDescrNum < colDescriptions.length
        ? colDescriptions[colDescrNum]
        : null;

    // Column separators (`|`/`:`) → a vertical rule spanning the whole array.
    // KaTeX inserts a `doubleRuleSep` gap between consecutive separators (for
    // `||`/`::`), then draws each as a thin bordered box of height `totalHeight`
    // shifted so it covers the array; here we model that as a [RuleNode] of
    // `ruleThickness` width spanning the array's full height/depth. KaTeX gives
    // the box `margin: 0 -ruleThickness/2`, i.e. zero net horizontal advance and
    // a centered rule — we replicate that with half-width negative kerns either
    // side so neighbouring columns are not pushed apart.
    var firstSeparator = true;
    while (colDescr != null && colDescr.isSeparator) {
      if (!firstSeparator) {
        cols.add(
          makeSpan(
            [KernNode(options.fontMetrics()['doubleRuleSep'])],
            classes: const ['arraycolsep'],
          ),
        );
      }

      // The array box spans box-y from `-offset` (top) to
      // `totalHeight - offset` (bottom); a full-height separator therefore has
      // height `offset` and depth `totalHeight - offset`. `:` renders dashed in
      // KaTeX (CSS `border-right: dashed`); `|` is solid.
      final separator = RuleNode(
        width: ruleThickness,
        height: offset,
        depth: totalHeight - offset,
        isDashed: colDescr.separator == ':',
      );
      cols.add(
        makeSpan(
          [
            KernNode(-ruleThickness / 2),
            separator,
            KernNode(-ruleThickness / 2),
          ],
          classes: const ['vertical-separator'],
        ),
      );

      firstSeparator = false;
      colDescrNum++;
      colDescr = colDescrNum < colDescriptions.length
          ? colDescriptions[colDescrNum]
          : null;
    }

    if (c >= nc) {
      break;
    }

    // Pre-gap.
    double sepwidth;
    if (c > 0 || (group.hskipBeforeAndAfter ?? false)) {
      sepwidth = colDescr?.pregap ?? arraycolsep;
      if (sepwidth != 0) {
        cols.add(
          makeSpan([KernNode(sepwidth)], classes: const ['arraycolsep']),
        );
      }
    }

    // Column vlist. Cells are built first so the column width (the widest
    // cell) is known before they are placed, because the horizontal offset
    // that realizes the column's alignment depends on it.
    final align = colDescr?.align ?? ColumnAlignment.center;
    final cells = <BoxNode>[];
    final shifts = <double>[];
    for (var r = 0; r < nr; r++) {
      final row = body[r];
      if (c >= row.cells.length) {
        continue;
      }
      final elem = row.cells[c];
      if (elem == null) {
        continue;
      }
      // Force the cell to the row's height/depth (KaTeX overrides
      // elem.height/depth). Model the strut as a zero-width rule alongside the
      // cell in an HBoxNode: HBoxNode takes max height/depth and sums widths (rule is
      // zero-width), so the cell keeps its advance but the row dimensions win.
      final strut = RuleNode(width: 0, height: row.height, depth: row.depth);
      cells.add(HBoxNode([strut, elem]));
      shifts.add(row.pos - offset);
    }
    if (cells.isNotEmpty) {
      var colWidth = 0.0;
      for (final cell in cells) {
        colWidth = math.max(colWidth, cell.width);
      }
      // KaTeX emits HTML and defers alignment to the CSS class `col-align-*`
      // (`text-align`). The box tree has no CSS, so the offset that class
      // implies has to be applied geometrically: pad each cell on the left by
      // the slack its alignment calls for. Without this every cell sits flush
      // at x=0 and all columns render left-aligned, which breaks the `&`
      // anchor in align/aligned and un-centers matrix columns.
      final colElems = <VListChild>[];
      for (var i = 0; i < cells.length; i++) {
        final cell = cells[i];
        final slack = colWidth - cell.width;
        final leftPad = switch (align) {
          ColumnAlignment.right => slack,
          ColumnAlignment.center => slack / 2,
          ColumnAlignment.left => 0.0,
        };
        colElems.add(
          VListChild.elem(
            leftPad == 0 ? cell : HBoxNode([KernNode(leftPad), cell]),
            shift: shifts[i],
          ),
        );
      }
      final colVList = makeVList(
        positionType: VListPositionType.individualShift,
        children: colElems,
      );
      cols.add(makeSpan([colVList], classes: ['col-align-${align.letter}']));
    }

    // Post-gap.
    if (c < nc - 1 || (group.hskipBeforeAndAfter ?? false)) {
      sepwidth = colDescr?.postgap ?? arraycolsep;
      if (sepwidth != 0) {
        cols.add(
          makeSpan([KernNode(sepwidth)], classes: const ['arraycolsep']),
        );
      }
    }

    c++;
    colDescrNum++;
  }

  BoxNode tableBody = makeSpan(cols, classes: const ['mtable']);

  // Draw \hline(s), if any. KaTeX wraps the table in a vlist and stacks a
  // full-width horizontal rule at each `hline.pos - offset` baseline shift.
  if (hlines.isNotEmpty) {
    final arrayWidth = tableBody.width;
    final vListElems = <VListChild>[VListChild.elem(tableBody)];
    for (final hline in hlines) {
      // A horizontal rule of full array width, `ruleThickness` tall, sitting at
      // the gap position. `\hdashline` draws dashed (KaTeX `makeLineSpan
      // ("hdashline")` = CSS dashed border); `\hline` is solid.
      final rule = RuleNode(
        width: arrayWidth,
        height: ruleThickness,
        isDashed: hline.isDashed,
      );
      vListElems.add(VListChild.elem(rule, shift: hline.pos - offset));
    }
    tableBody = makeVList(
      positionType: VListPositionType.individualShift,
      children: vListElems,
    );
  }

  // Equation tags. The parser records a tag per row: an explicit `\tag{…}`
  // (its nodes), an automatic number (the numbering of `{equation}` /
  // `{align}`), or none (`\nonumber`).
  //
  // Automatic numbers count from `KatexOptions.startingEquationNumber`
  // through the render-scoped [EquationCounter] — the port's equivalent of
  // the document-level CSS counter KaTeX.js counts with. Only rows that
  // draw a number consume one: like the CSS counter, a `\nonumber` row
  // neither draws nor advances the count. An explicit `\tag{…}` never
  // touches the counter.
  final tags = group.tags;
  if (tags != null && tags.isNotEmpty) {
    final tagSpans = <VListChild>[];
    var hasTag = false;
    for (var r = 0; r < tags.length && r < body.length; r++) {
      final tag = tags[r];
      final List<ParseNode>? tagBody;
      if (tag.content case final content?) {
        tagBody = content;
      } else if (tag.isNumbered) {
        tagBody = _autoTagNodes(options.equationCounter.take(), group.mode);
      } else {
        continue;
      }
      hasTag = true;
      final tagBox = makeSpan(
        buildExpression(tagBody, options, isRealGroup: true),
      );
      tagSpans.add(VListChild.elem(tagBox, shift: body[r].pos - offset));
    }
    if (hasTag) {
      final tagColumn = makeVList(
        positionType: VListPositionType.individualShift,
        children: tagSpans,
      );
      final tagCell = makeSpan([tagColumn], classes: const ['tag']);
      // `leqno` puts the number on the left.
      final row = group.leqno == true
          ? <BoxNode>[tagCell, tableBody]
          : <BoxNode>[tableBody, tagCell];
      return withAtomClass(makeFragment(row), 'mord', options: options);
    }
  }

  return withAtomClass(makeFragment([tableBody]), 'mord', options: options);
}

/// Builds the `(n)` label of an automatic equation number as parse nodes.
///
/// Mirrors exactly what the parser produces for the same characters
/// (`parseSymbol` → `_symbolNode`): the parentheses are open/close atoms
/// and the digits are mathord, so the label lays out as if the user had
/// typed it.
List<ParseNode> _autoTagNodes(int number, ParseMode mode) {
  final label = '($number)';
  final nodes = <ParseNode>[];
  for (var i = 0; i < label.length; i++) {
    final char = label[i];
    final data = Symbols.lookup(mode, char);
    if (data == null) continue; // Cannot happen for `(`, `)`, digits.
    final group = data.group;
    switch (group) {
      case SymbolGroup.bin:
      case SymbolGroup.rel:
      case SymbolGroup.open:
      case SymbolGroup.close:
      case SymbolGroup.punct:
      case SymbolGroup.inner:
        nodes.add(AtomParseNode(mode: mode, text: char, family: group));
      case SymbolGroup.mathord:
        nodes.add(MathOrdParseNode(mode: mode, text: char));
      case SymbolGroup.textord:
        nodes.add(TextOrdParseNode(mode: mode, text: char));
      case SymbolGroup.spacing:
        nodes.add(SpacingParseNode(mode: mode, text: char));
      case SymbolGroup.accent:
        nodes.add(AccentTokenParseNode(mode: mode, text: char));
      case SymbolGroup.op:
        nodes.add(OpTokenParseNode(mode: mode, text: char));
    }
  }
  return nodes;
}
