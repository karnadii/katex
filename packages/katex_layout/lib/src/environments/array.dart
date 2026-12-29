/// Array-family environments — a Dart port of the PARSER side of KaTeX's
/// `src/environments/array.ts` (`parseArray` + the environment handlers).
/// HTML/MathML builders are T-011 and omitted here.
library;

import 'package:katex_layout/src/ast/parse_node.dart';
import 'package:katex_layout/src/environments/cd.dart';
import 'package:katex_layout/src/environments/environment_spec.dart';
import 'package:katex_layout/src/parse/parse_error.dart';
import 'package:katex_layout/src/parse/parser.dart';
import 'package:katex_layout/src/parse/token.dart';

bool _registered = false;

/// Registers the MVP array-family environments exactly once.
void registerArrayEnvironments() {
  if (_registered) {
    return;
  }
  _registered = true;
  _registerArray();
  registerCdEnvironment();
  _registerSubarray();
  _registerMatrix();
  _registerCases();
  _registerAligned();
  _registerGather();
}

SymbolParseNode? _checkSymbolNode(ParseNode? node) =>
    node is SymbolParseNode ? node : null;

SymbolParseNode _assertSymbolNode(ParseNode node) {
  final sym = _checkSymbolNode(node);
  if (sym == null) {
    throw KatexParseException(
      'Expected node of symbol group type, got ${node.type}',
    );
  }
  return sym;
}

TextOrdParseNode _assertTextord(ParseNode node) =>
    assertNodeType(node, 'textord');

OrdGroupParseNode _assertOrdgroup(ParseNode node) =>
    assertNodeType(node, 'ordgroup');

StylingParseNode _assertStyling(ParseNode node) =>
    assertNodeType(node, 'styling');

/// Reads `\hline`/`\hdashline` markers (each entry tells if it is dashed).
List<bool> _getHLines(Parser parser) {
  final hlineInfo = <bool>[];
  parser.consumeSpaces();
  var nxt = parser.fetch().text;
  if (nxt == r'\relax') {
    parser
      ..consume()
      ..consumeSpaces();
    nxt = parser.fetch().text;
  }
  while (nxt == r'\hline' || nxt == r'\hdashline') {
    parser.consume();
    hlineInfo.add(nxt == r'\hdashline');
    parser.consumeSpaces();
    nxt = parser.fetch().text;
  }
  return hlineInfo;
}

/// Returns the auto-tag mode for an environment name.
bool? _getAutoTag(String name) {
  if (!name.contains('ed')) {
    return !name.contains('*');
  }
  return null;
}

/// Cell style based on whether the env name starts with 'd'.
MathStyle _dCellStyle(String envName) =>
    envName.startsWith('d') ? MathStyle.display : MathStyle.text;

/// Parse-array payload, mirroring KaTeX's options object to `parseArray`.
class _ArrayPayload {
  _ArrayPayload({
    this.hskipBeforeAndAfter,
    this.addJot,
    this.cols,
    this.arraystretch,
    this.colSeparationType,
    this.autoTag,
    this.emptySingleRow = false,
    this.maxNumCols,
    this.leqno,
  });

  bool? hskipBeforeAndAfter;
  bool? addJot;
  List<AlignSpec>? cols;
  double? arraystretch;
  ColumnSeparationType? colSeparationType;
  bool? autoTag;

  /// Whether the environment is a single-row environment (e.g. {equation}).
  ///
  /// A single-row environment does not define `\cr`, so a `\\` inside it is
  /// a parse error rather than a row break — which is what KaTeX does for
  /// `{equation}`.
  bool singleRow = false;
  bool emptySingleRow;
  int? maxNumCols;
  bool? leqno;
}

/// Parses the body of an array-like environment into an [ArrayParseNode].
ArrayParseNode _parseArray(
  Parser parser,
  _ArrayPayload payload,
  MathStyle style,
) {
  parser.gullet.beginGroup();
  if (!payload.singleRow) {
    parser.gullet.macros.set(r'\cr', r'\\\relax');
  }

  var arraystretch = payload.arraystretch;
  if (arraystretch == null) {
    final stretch = parser.gullet.expandMacroAsText(r'\arraystretch');
    if (stretch == null) {
      arraystretch = 1;
    } else {
      final parsed = double.tryParse(stretch);
      if (parsed == null || !parsed.isFinite || parsed < 0 || parsed > 1e6) {
        throw KatexParseException('Invalid \\arraystretch: $stretch');
      }
      arraystretch = parsed;
    }
  }

  parser.gullet.beginGroup();

  var row = <ParseNode>[];
  final body = <List<ParseNode>>[row];
  final rowGaps = <Measurement?>[];
  final hLinesBeforeRow = <List<bool>>[];
  final autoTag = payload.autoTag;
  final tags = autoTag != null ? <ArrayRowTag>[] : null;

  void beginRow() {
    if (autoTag ?? false) {
      parser.gullet.macros.set(r'\@eqnsw', '1', global: true);
    }
  }

  void endRow() {
    if (tags != null) {
      if (parser.gullet.macros.get(r'\df@tag') != null) {
        tags.add(
          ArrayRowTag.explicit(parser.subparse(<Token>[Token(r'\df@tag')])),
        );
        parser.gullet.macros.set(r'\df@tag', null, global: true);
      } else {
        tags.add(
          (autoTag ?? false) && parser.gullet.macros.get(r'\@eqnsw') == '1'
              ? ArrayRowTag.numbered
              : ArrayRowTag.none,
        );
      }
    }
  }

  beginRow();
  hLinesBeforeRow.add(_getHLines(parser));

  while (true) {
    final cellBody = parser.parseExpression(
      breakOnInfix: false,
      breakOnTokenText: payload.singleRow ? r'\end' : r'\\',
    );
    parser.gullet
      ..endGroup()
      ..beginGroup();
    ParseNode cell = OrdGroupParseNode(mode: parser.mode, body: cellBody);
    cell = StylingParseNode(
      mode: parser.mode,
      style: style,
      resetFont: true,
      body: <ParseNode>[cell],
    );
    row.add(cell);

    final next = parser.fetch().text;
    if (next == '&') {
      if (payload.maxNumCols != null && row.length == payload.maxNumCols) {
        if (payload.singleRow || payload.colSeparationType != null) {
          throw KatexParseException('Too many tab characters: &');
        } else {
          parser.settings.reportNonstrict(
            'textEnv',
            'Too few columns specified in the {array} column argument.',
          );
        }
      }
      parser.consume();
    } else if (next == r'\end') {
      endRow();
      // Drop a trailing empty single-cell row (\crcr behavior).
      final last = row.length == 1 ? row[0] : null;
      if (row.length == 1 &&
          last is StylingParseNode &&
          last.body.length == 1 &&
          last.body[0] is OrdGroupParseNode &&
          (last.body[0] as OrdGroupParseNode).body.isEmpty &&
          (body.length > 1 || !payload.emptySingleRow)) {
        body.removeLast();
      }
      if (hLinesBeforeRow.length < body.length + 1) {
        hLinesBeforeRow.add(<bool>[]);
      }
      break;
    } else if (next == r'\\') {
      parser.consume();
      SizeParseNode? size;
      if (parser.gullet.future().text != ' ') {
        size = parser.parseSizeGroup(true);
      }
      rowGaps.add(size?.value);
      endRow();
      hLinesBeforeRow.add(_getHLines(parser));
      row = <ParseNode>[];
      body.add(row);
      beginRow();
    } else {
      throw KatexParseException(r'Expected & or \\ or \cr or \end');
    }
  }

  parser.gullet
    ..endGroup()
    ..endGroup();

  return ArrayParseNode(
    mode: parser.mode,
    body: body,
    rowGaps: rowGaps,
    hLinesBeforeRow: hLinesBeforeRow,
    arraystretch: arraystretch,
    addJot: payload.addJot,
    cols: payload.cols,
    hskipBeforeAndAfter: payload.hskipBeforeAndAfter,
    colSeparationType: payload.colSeparationType,
    tags: tags,
    leqno: payload.leqno,
  );
}

// ---------------------------------------------------------------------------
// {array} / {darray}
// ---------------------------------------------------------------------------

void _registerArray() {
  defineEnvironment(
    <String>['array', 'darray'],
    EnvSpec(
      type: 'array',
      numArgs: 1,
      handler: (context, args, optArgs) {
        final symNode = _checkSymbolNode(args[0]);
        final colalign = symNode != null
            ? <ParseNode>[args[0]]
            : _assertOrdgroup(args[0]).body;
        final cols = colalign.map((nde) {
          final node = _assertSymbolNode(nde);
          final ca = node.text;
          if (ColumnAlignment.fromLetter(ca) case final align?) {
            return AlignSpec.align(align);
          } else if (ca == '|') {
            return const AlignSpec.separator('|');
          } else if (ca == ':') {
            return const AlignSpec.separator(':');
          }
          throw KatexParseException('Unknown column alignment: $ca');
        }).toList();
        return _parseArray(
          context.parser,
          _ArrayPayload(
            cols: cols,
            hskipBeforeAndAfter: true,
            maxNumCols: cols.length,
          ),
          _dCellStyle(context.envName),
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// subarray (used by \substack)
// ---------------------------------------------------------------------------

void _registerSubarray() {
  defineEnvironment(
    <String>['subarray'],
    EnvSpec(
      type: 'array',
      numArgs: 1,
      handler: (context, args, optArgs) {
        // Parsing of {subarray} is similar to {array}.
        final symNode = _checkSymbolNode(args[0]);
        final colalign = symNode != null
            ? <ParseNode>[args[0]]
            : _assertOrdgroup(args[0]).body;
        final cols = colalign.map((nde) {
          final node = _assertSymbolNode(nde);
          final ca = node.text;
          // {subarray} only recognizes "l" & "c".
          final align = ColumnAlignment.fromLetter(ca);
          if (align != null && align != ColumnAlignment.right) {
            return AlignSpec.align(align);
          }
          throw KatexParseException('Unknown column alignment: $ca');
        }).toList();
        if (cols.length > 1) {
          throw KatexParseException('{subarray} can contain only one column');
        }
        final res = _parseArray(
          context.parser,
          _ArrayPayload(
            cols: cols,
            hskipBeforeAndAfter: false,
            arraystretch: 0.5,
            maxNumCols: cols.length,
          ),
          MathStyle.script,
        );
        if (res.body.isNotEmpty && res.body[0].length > 1) {
          throw KatexParseException('{subarray} can contain only one column');
        }
        return res;
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// matrix family
// ---------------------------------------------------------------------------

const Map<String, List<String>?> _matrixDelimiters = <String, List<String>?>{
  'matrix': null,
  'pmatrix': <String>['(', ')'],
  'bmatrix': <String>['[', ']'],
  'Bmatrix': <String>[r'\{', r'\}'],
  'vmatrix': <String>['|', '|'],
  'Vmatrix': <String>[r'\Vert', r'\Vert'],
  'smallmatrix': null,
};

void _registerMatrix() {
  defineEnvironment(
    <String>[
      'matrix',
      'pmatrix',
      'bmatrix',
      'Bmatrix',
      'vmatrix',
      'Vmatrix',
      'smallmatrix',
      'matrix*',
      'pmatrix*',
      'bmatrix*',
      'Bmatrix*',
      'vmatrix*',
      'Vmatrix*',
    ],
    EnvSpec(
      type: 'array',
      numArgs: 0,
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final baseName = context.envName.replaceAll('*', '');
        final delimiters = _matrixDelimiters[baseName];
        var colAlign = ColumnAlignment.center;
        final isSmallMatrix = baseName == 'smallmatrix';
        final payload = _ArrayPayload(
          hskipBeforeAndAfter: false,
          cols: <AlignSpec>[AlignSpec.align(colAlign)],
          // `smallmatrix` is set in SCRIPT style with half the row spacing
          // and amsmath's narrow column separation — KaTeX's "a variant of
          // matrix with a smaller font size" means smaller glyphs.
          arraystretch: isSmallMatrix ? 0.5 : null,
          colSeparationType: isSmallMatrix ? ColumnSeparationType.small : null,
        );
        if (context.envName.endsWith('*')) {
          parser.consumeSpaces();
          if (parser.fetch().text == '[') {
            parser
              ..consume()
              ..consumeSpaces();
            colAlign =
                ColumnAlignment.fromLetter(parser.fetch().text) ??
                (throw KatexParseException('Expected l or c or r'));
            parser
              ..consume()
              ..consumeSpaces()
              ..expect(']')
              ..consume();
            payload.cols = <AlignSpec>[AlignSpec.align(colAlign)];
          }
        }
        final res = _parseArray(
          parser,
          payload,
          isSmallMatrix ? MathStyle.script : _dCellStyle(context.envName),
        );
        final numCols = res.body.fold<int>(
          0,
          (max, row) => row.length > max ? row.length : max,
        );
        final resWithCols = res.copyWith(
          cols: List<AlignSpec>.generate(
            numCols,
            (_) => AlignSpec.align(colAlign),
          ),
        );
        if (delimiters == null) {
          return resWithCols;
        }
        return LeftRightParseNode(
          mode: context.mode,
          body: <ParseNode>[resWithCols],
          left: delimiters[0],
          right: delimiters[1],
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// {cases} family
// ---------------------------------------------------------------------------

void _registerCases() {
  defineEnvironment(
    <String>['cases', 'dcases', 'rcases', 'drcases'],
    EnvSpec(
      type: 'array',
      numArgs: 0,
      handler: (context, args, optArgs) {
        final payload = _ArrayPayload(
          arraystretch: 1.2,
          cols: <AlignSpec>[
            const AlignSpec.align(ColumnAlignment.left, pregap: 0, postgap: 1),
            const AlignSpec.align(ColumnAlignment.left, pregap: 0, postgap: 0),
          ],
        );
        final res = _parseArray(
          context.parser,
          payload,
          _dCellStyle(context.envName),
        );
        return LeftRightParseNode(
          mode: context.mode,
          body: <ParseNode>[res],
          left: context.envName.contains('r') ? '.' : r'\{',
          right: context.envName.contains('r') ? r'\}' : '.',
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// align / aligned / split family
// ---------------------------------------------------------------------------

void _validateAmsEnvironmentContext(EnvContext context) {
  if (!context.parser.settings.displayMode) {
    throw KatexParseException(
      '{${context.envName}} can be used only in display mode.',
    );
  }
}

ArrayParseNode _alignedHandler(EnvContext context, List<ParseNode> args) {
  if (!context.envName.contains('ed')) {
    _validateAmsEnvironmentContext(context);
  }
  final cols = <AlignSpec>[];
  final isSplit = context.envName == 'split';
  final res = _parseArray(
    context.parser,
    _ArrayPayload(
      cols: cols,
      addJot: true,
      autoTag: isSplit ? null : _getAutoTag(context.envName),
      emptySingleRow: true,
      colSeparationType: context.envName.contains('at')
          ? ColumnSeparationType.alignat
          : null,
      maxNumCols: isSplit ? 2 : null,
      leqno: context.parser.settings.leqno,
    ),
    MathStyle.display,
  );

  var numMaths = 0;
  var numCols = 0;
  final emptyGroup = OrdGroupParseNode(mode: context.mode, body: <ParseNode>[]);
  final arg0 = args.isNotEmpty ? args[0] : null;
  if (arg0 is OrdGroupParseNode) {
    final txt = StringBuffer();
    for (final node in arg0.body) {
      txt.write(_assertTextord(node).text);
    }
    // A short declaration must not allocate an unbounded list of columns.
    final count = int.tryParse(txt.toString(), radix: 10);
    if (count == null || count < 1 || count > 10000) {
      throw KatexParseException('Expected 1 to 10000 alignment pairs');
    }
    numMaths = count;
    numCols = numMaths * 2;
  }
  final isAligned = numCols == 0;
  for (final row in res.body) {
    for (var i = 1; i < row.length; i += 2) {
      final styling = _assertStyling(row[i]);
      final ordgroup = _assertOrdgroup(styling.body[0]);
      ordgroup.body.insert(0, emptyGroup);
    }
    if (!isAligned) {
      final curMaths = row.length / 2;
      if (numMaths < curMaths) {
        throw KatexParseException(
          'Too many math in a row: expected $numMaths, but got $curMaths',
        );
      }
    } else if (numCols < row.length) {
      numCols = row.length;
    }
  }

  for (var i = 0; i < numCols; ++i) {
    var align = ColumnAlignment.right;
    var pregap = 0.0;
    if (i.isOdd) {
      align = ColumnAlignment.left;
    } else if (i > 0 && isAligned) {
      pregap = 1;
    }
    final spec = AlignSpec.align(align, pregap: pregap, postgap: 0);
    if (i < cols.length) {
      cols[i] = spec;
    } else {
      cols.add(spec);
    }
  }

  return res.copyWith(
    cols: cols,
    colSeparationType: isAligned
        ? ColumnSeparationType.align
        : ColumnSeparationType.alignat,
  );
}

void _registerAligned() {
  defineEnvironment(
    <String>['align', 'align*', 'aligned', 'split'],
    EnvSpec(
      type: 'array',
      numArgs: 0,
      handler: (context, args, optArgs) => _alignedHandler(context, args),
    ),
  );

  defineEnvironment(
    <String>['alignat', 'alignat*', 'alignedat'],
    EnvSpec(
      type: 'array',
      numArgs: 1,
      handler: (context, args, optArgs) => _alignedHandler(context, args),
    ),
  );
}

// ---------------------------------------------------------------------------
// gather / equation family
// ---------------------------------------------------------------------------

/// Parses the body of a `gather`/`gather*`/`equation`/`equation*`.
///
/// Both are *centred* environments: every row is a single centred cell, and
/// `&` is not an alignment point (KaTeX rejects it). `gather` is not
/// numbered; `equation` is, and is a single-row environment (a `\\` inside it
/// is an error, not a row break).
ArrayParseNode _gatherHandler(
  EnvContext context,
  List<ParseNode> args, {
  required bool autoTag,
  required bool singleRow,
  bool requireDisplayMode = true,
  bool centred = true,
  int? maxNumCols,
}) {
  if (requireDisplayMode) {
    _validateAmsEnvironmentContext(context);
  }
  final res = _parseArray(
    context.parser,
    _ArrayPayload(
      cols: centred
          ? <AlignSpec>[AlignSpec.align(ColumnAlignment.center)]
          : null,
      addJot: centred,
      autoTag: autoTag,
      emptySingleRow: true,
      maxNumCols: maxNumCols,
      leqno: context.parser.settings.leqno,
    )..singleRow = singleRow,
    MathStyle.display,
  );
  for (final row in res.body) {
    if (row.length > 1) {
      throw KatexParseException(
        '{${context.envName}} does not allow & alignment points',
      );
    }
  }
  return res;
}

void _registerGather() {
  defineEnvironment(
    // `gathered` is the same environment without the display-mode
    // requirement and without numbering — upstream registers all three
    // together.
    <String>['gathered', 'gather', 'gather*'],
    EnvSpec(
      type: 'array',
      numArgs: 0,
      handler: (context, args, optArgs) => _gatherHandler(
        context,
        args,
        autoTag: context.envName == 'gather',
        singleRow: false,
        requireDisplayMode: !context.envName.contains('ed'),
      ),
    ),
  );

  defineEnvironment(
    <String>['equation', 'equation*'],
    EnvSpec(
      type: 'array',
      numArgs: 0,
      handler: (context, args, optArgs) => _gatherHandler(
        context,
        args,
        autoTag: !context.envName.endsWith('*'),
        singleRow: true,
        // Upstream's {equation} is a single row with at most one column and
        // no centred column of its own.
        centred: false,
        maxNumCols: 1,
      ),
    ),
  );
}
