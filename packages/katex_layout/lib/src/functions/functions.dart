/// Registration of the MVP function set, porting the PARSER handlers from
/// KaTeX's `src/functions/*.ts` (`defineFunction` calls). HTML/MathML builders
/// are T-011 and intentionally omitted here.
library;

import 'package:katex_layout/src/ast/parse_node.dart';
import 'package:katex_layout/src/environments/array.dart' as array_env;
import 'package:katex_layout/src/environments/environment_spec.dart';
import 'package:katex_layout/src/functions/cr.dart' as cr_fn;
import 'package:katex_layout/src/functions/enclose.dart' as enclose_fn;
import 'package:katex_layout/src/functions/function_spec.dart';
import 'package:katex_layout/src/functions/includegraphics.dart'
    as includegraphics_fn;
import 'package:katex_layout/src/functions/macro_functions.dart';
import 'package:katex_layout/src/parse/macro_expander.dart';
import 'package:katex_layout/src/parse/macros.dart' show MacroExpansion;
import 'package:katex_layout/src/parse/parse_error.dart';
import 'package:katex_layout/src/parse/parser.dart' show Parser;
import 'package:katex_layout/src/parse/token.dart';
import 'package:katex_layout/src/symbols/symbols.dart';

bool _registered = false;

/// Registers the builtin functions and environments exactly once.
void ensureRegistered() {
  if (_registered) {
    return;
  }
  _registered = true;
  _registerGenfrac();
  _registerSqrt();
  _registerOp();
  _registerOperatorname();
  _registerDelimiters();
  _registerAccent();
  _registerAccentUnder();
  _registerFont();
  _registerColor();
  _registerSizing();
  _registerStyling();
  _registerOverlineUnderline();
  _registerText();
  _registerMclass();
  _registerKern();
  _registerRelax();
  _registerEnvironmentCommands();
  _registerGenfracExtras();
  _registerMathChoice();
  _registerHtmlMathml();
  _registerHtml();
  _registerHref();
  _registerPhantom();
  _registerSmash();
  _registerLap();
  _registerHorizBrace();
  _registerXArrow();
  _registerDef();
  _registerChar();
  _registerVerb();
  _registerRaiseBox();
  _registerVcenter();
  _registerPmb();
  _registerHbox();
  _registerRule();
  _registerMath();
  enclose_fn.registerEnclose();
  includegraphics_fn.registerIncludegraphics();
  cr_fn.registerCr();
  array_env.registerArrayEnvironments();
  _registerCd();
  ensureMacrosRegistered();
}

// ---------------------------------------------------------------------------
// Helpers shared by handlers
// ---------------------------------------------------------------------------

/// Asserts [node] is a [TextOrdParseNode] and returns it.
TextOrdParseNode _assertTextord(ParseNode node) =>
    assertNodeType(node, 'textord');

SizeParseNode _assertSize(ParseNode node) => assertNodeType(node, 'size');

ColorTokenParseNode _assertColorToken(ParseNode node) =>
    assertNodeType(node, 'color-token');

/// Returns [node] if it is a symbol parse node, else `null`.
SymbolParseNode? _checkSymbolNode(ParseNode? node) =>
    node is SymbolParseNode ? node : null;

bool _isCharacterBox(ParseNode node) {
  // Mirrors KaTeX's utils.isCharacterBox for the MVP node set.
  final base = node is OrdGroupParseNode && node.body.isNotEmpty
      ? node.body[0]
      : node;
  return base is MathOrdParseNode ||
      base is TextOrdParseNode ||
      base is AtomParseNode ||
      base is SpacingParseNode;
}

// ---------------------------------------------------------------------------
// genfrac.ts
// ---------------------------------------------------------------------------

ParseNode _wrapWithStyle(GenfracParseNode frac, MathStyle? style) {
  if (style == null) {
    return frac;
  }
  return StylingParseNode(
    mode: frac.mode,
    style: style,
    body: <ParseNode>[frac],
  );
}

void _registerGenfrac() {
  defineFunction(
    <String>[
      r'\cfrac',
      r'\dfrac',
      r'\frac',
      r'\tfrac',
      r'\dbinom',
      r'\binom',
      r'\tbinom',
      r'\\atopfrac',
      r'\\bracefrac',
      r'\\brackfrac',
    ],
    FunctionSpec(
      type: 'genfrac',
      numArgs: 2,
      allowedInArgument: true,
      handler: (context, args, optArgs) {
        final numer = args[0];
        final denom = args[1];
        final funcName = context.funcName;
        bool hasBarLine;
        String? leftDelim;
        String? rightDelim;
        switch (funcName) {
          case r'\cfrac':
          case r'\dfrac':
          case r'\frac':
          case r'\tfrac':
            hasBarLine = true;
          case r'\\atopfrac':
            hasBarLine = false;
          case r'\dbinom':
          case r'\binom':
          case r'\tbinom':
            hasBarLine = false;
            leftDelim = '(';
            rightDelim = ')';
          case r'\\bracefrac':
            hasBarLine = false;
            leftDelim = r'\{';
            rightDelim = r'\}';
          case r'\\brackfrac':
            hasBarLine = false;
            leftDelim = '[';
            rightDelim = ']';
          default:
            throw KatexParseException('Unrecognized genfrac command');
        }
        final continued = funcName == r'\cfrac';
        MathStyle? style;
        if (continued || funcName.startsWith(r'\d')) {
          style = MathStyle.display;
        } else if (funcName.startsWith(r'\t')) {
          style = MathStyle.text;
        }
        return _wrapWithStyle(
          GenfracParseNode(
            mode: context.parser.mode,
            numer: numer,
            denom: denom,
            continued: continued,
            hasBarLine: hasBarLine,
            leftDelim: leftDelim,
            rightDelim: rightDelim,
          ),
          style,
        );
      },
    ),
  );

  // Infix fractions (\over, \atop, \choose, \brace, \brack).
  defineFunction(
    <String>[r'\over', r'\choose', r'\atop', r'\brace', r'\brack'],
    FunctionSpec(
      type: 'infix',
      numArgs: 0,
      infix: true,
      handler: (context, args, optArgs) {
        final String replaceWith;
        switch (context.funcName) {
          case r'\over':
            replaceWith = r'\frac';
          case r'\choose':
            replaceWith = r'\binom';
          case r'\atop':
            replaceWith = r'\\atopfrac';
          case r'\brace':
            replaceWith = r'\\bracefrac';
          case r'\brack':
            replaceWith = r'\\brackfrac';
          default:
            throw KatexParseException('Unrecognized infix genfrac command');
        }
        return InfixParseNode(
          mode: context.parser.mode,
          replaceWith: replaceWith,
          token: context.token?.text,
        );
      },
    ),
  );

  const stylArray = <MathStyle>[
    MathStyle.display,
    MathStyle.text,
    MathStyle.script,
    MathStyle.scriptscript,
  ];

  String? delimFromValue(String delimString) {
    if (delimString.isNotEmpty) {
      return delimString == '.' ? null : delimString;
    }
    return null;
  }

  defineFunction(
    <String>[r'\genfrac'],
    FunctionSpec(
      type: 'genfrac',
      numArgs: 6,
      allowedInArgument: true,
      argTypes: const <ArgType?>[
        ArgType.math,
        ArgType.math,
        ArgType.size,
        ArgType.text,
        ArgType.math,
        ArgType.math,
      ],
      handler: (context, args, optArgs) {
        final numer = args[4];
        final denom = args[5];
        final leftNode = normalizeArgument(args[0]);
        final leftDelim =
            leftNode is AtomParseNode && leftNode.family == SymbolGroup.open
            ? delimFromValue(leftNode.text)
            : null;
        final rightNode = normalizeArgument(args[1]);
        final rightDelim =
            rightNode is AtomParseNode && rightNode.family == SymbolGroup.close
            ? delimFromValue(rightNode.text)
            : null;
        final barNode = _assertSize(args[2]);
        bool hasBarLine;
        Measurement? barSize;
        if (barNode.isBlank) {
          hasBarLine = true;
        } else {
          barSize = barNode.value;
          hasBarLine = barSize.number > 0;
        }
        MathStyle? size;
        final styl = args[3];
        final styles = styl is OrdGroupParseNode ? styl.body : [styl];
        if (styles.isNotEmpty) {
          final node = styles.first;
          final index = node is TextOrdParseNode
              ? int.tryParse(node.text)
              : null;
          if (styles.length != 1 ||
              index == null ||
              index < 0 ||
              index >= stylArray.length) {
            throw KatexParseException(
              'Expected a fraction style from 0 to 3',
              loc: node.loc,
            );
          }
          size = stylArray[index];
        }
        return _wrapWithStyle(
          GenfracParseNode(
            mode: context.parser.mode,
            numer: numer,
            denom: denom,
            continued: false,
            hasBarLine: hasBarLine,
            barSize: barSize,
            leftDelim: leftDelim,
            rightDelim: rightDelim,
          ),
          size,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// sqrt.ts
// ---------------------------------------------------------------------------

void _registerSqrt() {
  defineFunction(
    <String>[r'\sqrt'],
    FunctionSpec(
      type: 'sqrt',
      numArgs: 1,
      numOptionalArgs: 1,
      handler: (context, args, optArgs) {
        final index = optArgs[0];
        final body = args[0];
        return SqrtParseNode(
          mode: context.parser.mode,
          body: body,
          index: index,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// op.ts + operatorname.ts
// ---------------------------------------------------------------------------

const Map<String, String> _singleCharBigOps = <String, String>{
  '∏': r'\prod',
  '∐': r'\coprod',
  '∑': r'\sum',
  '⋀': r'\bigwedge',
  '⋁': r'\bigvee',
  '⋂': r'\bigcap',
  '⋃': r'\bigcup',
  '⨀': r'\bigodot',
  '⨁': r'\bigoplus',
  '⨂': r'\bigotimes',
  '⨄': r'\biguplus',
  '⨆': r'\bigsqcup',
};

const Map<String, String> _singleCharIntegrals = <String, String>{
  '∫': r'\int',
  '∬': r'\iint',
  '∭': r'\iiint',
  '∮': r'\oint',
  '∯': r'\oiint',
  '∰': r'\oiiint',
};

void _registerOp() {
  // Big symbol operators with limits.
  defineFunction(
    <String>[
      r'\coprod',
      r'\bigvee',
      r'\bigwedge',
      r'\biguplus',
      r'\bigcap',
      r'\bigcup',
      r'\intop',
      r'\prod',
      r'\sum',
      r'\bigotimes',
      r'\bigoplus',
      r'\bigodot',
      r'\bigsqcup',
      r'\smallint',
      '∏',
      '∐',
      '∑',
      '⋀',
      '⋁',
      '⋂',
      '⋃',
      '⨀',
      '⨁',
      '⨂',
      '⨄',
      '⨆',
    ],
    FunctionSpec(
      type: 'op',
      numArgs: 0,
      handler: (context, args, optArgs) {
        var fName = context.funcName;
        if (fName.length == 1) {
          fName = _singleCharBigOps[fName]!;
        }
        return OpParseNode(
          mode: context.parser.mode,
          limits: true,
          parentIsSupSub: false,
          symbol: true,
          name: fName,
        );
      },
    ),
  );

  // \mathop.
  defineFunction(
    <String>[r'\mathop'],
    FunctionSpec(
      type: 'op',
      numArgs: 1,
      primitive: true,
      handler: (context, args, optArgs) {
        return OpParseNode(
          mode: context.parser.mode,
          limits: false,
          parentIsSupSub: false,
          symbol: false,
          body: ordargument(args[0]),
        );
      },
    ),
  );

  // No limits, not symbols (\sin, \cos, …).
  defineFunction(
    <String>[
      r'\arcsin',
      r'\arccos',
      r'\arctan',
      r'\arctg',
      r'\arcctg',
      r'\arg',
      r'\ch',
      r'\cos',
      r'\cosec',
      r'\cosh',
      r'\cot',
      r'\cotg',
      r'\coth',
      r'\csc',
      r'\ctg',
      r'\cth',
      r'\deg',
      r'\dim',
      r'\exp',
      r'\hom',
      r'\ker',
      r'\lg',
      r'\ln',
      r'\log',
      r'\sec',
      r'\sin',
      r'\sinh',
      r'\sh',
      r'\tan',
      r'\tanh',
      r'\tg',
      r'\th',
    ],
    FunctionSpec(
      type: 'op',
      numArgs: 0,
      handler: (context, args, optArgs) {
        return OpParseNode(
          mode: context.parser.mode,
          limits: false,
          parentIsSupSub: false,
          symbol: false,
          name: context.funcName,
        );
      },
    ),
  );

  // Limits, not symbols (\lim, \max, …).
  defineFunction(
    <String>[
      r'\det',
      r'\gcd',
      r'\inf',
      r'\lim',
      r'\max',
      r'\min',
      r'\Pr',
      r'\sup',
    ],
    FunctionSpec(
      type: 'op',
      numArgs: 0,
      handler: (context, args, optArgs) {
        return OpParseNode(
          mode: context.parser.mode,
          limits: true,
          parentIsSupSub: false,
          symbol: false,
          name: context.funcName,
        );
      },
    ),
  );

  // No limits, symbols (\int, \oint, …).
  defineFunction(
    <String>[
      r'\int',
      r'\iint',
      r'\iiint',
      r'\oint',
      r'\oiint',
      r'\oiiint',
      '∫',
      '∬',
      '∭',
      '∮',
      '∯',
      '∰',
    ],
    FunctionSpec(
      type: 'op',
      numArgs: 0,
      allowedInArgument: true,
      handler: (context, args, optArgs) {
        var fName = context.funcName;
        if (fName.length == 1) {
          fName = _singleCharIntegrals[fName]!;
        }
        return OpParseNode(
          mode: context.parser.mode,
          limits: false,
          parentIsSupSub: false,
          symbol: true,
          name: fName,
        );
      },
    ),
  );
}

void _registerOperatorname() {
  defineFunction(
    <String>[r'\operatorname@', r'\operatornamewithlimits'],
    FunctionSpec(
      type: 'operatorname',
      numArgs: 1,
      handler: (context, args, optArgs) {
        return OperatorNameParseNode(
          mode: context.parser.mode,
          body: ordargument(args[0]),
          alwaysHandleSupSub: context.funcName == r'\operatornamewithlimits',
          limits: false,
          parentIsSupSub: false,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// delimsizing.ts (\left/\right, \bigl etc.)
// ---------------------------------------------------------------------------

const Set<String> _delimiters = <String>{
  '(',
  r'\lparen',
  ')',
  r'\rparen',
  '[',
  r'\lbrack',
  ']',
  r'\rbrack',
  r'\{',
  r'\lbrace',
  r'\}',
  r'\rbrace',
  r'\lfloor',
  r'\rfloor',
  '⌊',
  '⌋',
  r'\lceil',
  r'\rceil',
  '⌈',
  '⌉',
  '<',
  '>',
  r'\langle',
  '⟨',
  r'\rangle',
  '⟩',
  r'\lt',
  r'\gt',
  r'\lvert',
  r'\rvert',
  r'\lVert',
  r'\rVert',
  r'\lgroup',
  r'\rgroup',
  '⟮',
  '⟯',
  r'\lmoustache',
  r'\rmoustache',
  '⎰',
  '⎱',
  '/',
  r'\backslash',
  '|',
  r'\vert',
  r'\|',
  r'\Vert',
  r'\uparrow',
  r'\Uparrow',
  r'\downarrow',
  r'\Downarrow',
  r'\updownarrow',
  r'\Updownarrow',
  '.',
};

SymbolParseNode _checkDelimiter(ParseNode delim, FunctionContext context) {
  final symDelim = _checkSymbolNode(delim);
  if (symDelim != null && _delimiters.contains(symDelim.text)) {
    return symDelim;
  } else if (symDelim != null) {
    throw KatexParseException(
      "Invalid delimiter '${symDelim.text}' after '${context.funcName}'",
      loc: context.token?.loc,
    );
  } else {
    throw KatexParseException(
      "Invalid delimiter type '${delim.type}'",
      loc: context.token?.loc,
    );
  }
}

const Map<String, ({MathClass mclass, DelimiterSize size})> _delimiterSizes =
    <String, ({MathClass mclass, DelimiterSize size})>{
      r'\bigl': (mclass: MathClass.mopen, size: DelimiterSize.size1),
      r'\Bigl': (mclass: MathClass.mopen, size: DelimiterSize.size2),
      r'\biggl': (mclass: MathClass.mopen, size: DelimiterSize.size3),
      r'\Biggl': (mclass: MathClass.mopen, size: DelimiterSize.size4),
      r'\bigr': (mclass: MathClass.mclose, size: DelimiterSize.size1),
      r'\Bigr': (mclass: MathClass.mclose, size: DelimiterSize.size2),
      r'\biggr': (mclass: MathClass.mclose, size: DelimiterSize.size3),
      r'\Biggr': (mclass: MathClass.mclose, size: DelimiterSize.size4),
      r'\bigm': (mclass: MathClass.mrel, size: DelimiterSize.size1),
      r'\Bigm': (mclass: MathClass.mrel, size: DelimiterSize.size2),
      r'\biggm': (mclass: MathClass.mrel, size: DelimiterSize.size3),
      r'\Biggm': (mclass: MathClass.mrel, size: DelimiterSize.size4),
      r'\big': (mclass: MathClass.mord, size: DelimiterSize.size1),
      r'\Big': (mclass: MathClass.mord, size: DelimiterSize.size2),
      r'\bigg': (mclass: MathClass.mord, size: DelimiterSize.size3),
      r'\Bigg': (mclass: MathClass.mord, size: DelimiterSize.size4),
    };

void _registerDelimiters() {
  defineFunction(
    _delimiterSizes.keys.toList(),
    FunctionSpec(
      type: 'delimsizing',
      numArgs: 1,
      argTypes: const <ArgType?>[ArgType.primitive],
      handler: (context, args, optArgs) {
        final delim = _checkDelimiter(args[0], context);
        final info = _delimiterSizes[context.funcName]!;
        return DelimsizingParseNode(
          mode: context.parser.mode,
          size: info.size,
          mclass: info.mclass,
          delim: delim.text,
        );
      },
    ),
  );

  // \right — produces a transient leftright-right consumed by \left.
  defineFunction(
    <String>[r'\right'],
    FunctionSpec(
      type: 'leftright-right',
      numArgs: 1,
      primitive: true,
      handler: (context, args, optArgs) {
        final color = context.parser.gullet.macros.get(r'\current@color');
        if (color != null && color is! String) {
          throw KatexParseException(
            r'\current@color set to non-string in \right',
          );
        }
        return LeftRightRightParseNode(
          mode: context.parser.mode,
          delim: _checkDelimiter(args[0], context).text,
          color: color is String ? color : null,
        );
      },
    ),
  );

  // \left — parses the implicit body up to \right.
  defineFunction(
    <String>[r'\left'],
    FunctionSpec(
      type: 'leftright',
      numArgs: 1,
      primitive: true,
      handler: (context, args, optArgs) {
        final delim = _checkDelimiter(args[0], context);
        final parser = context.parser;
        parser.leftrightDepth++;
        final body = parser.parseExpression(breakOnInfix: false);
        parser.leftrightDepth--;
        parser.expect(r'\right', consume: false);
        final right = parser.parseFunction(null, null);
        if (right is! LeftRightRightParseNode) {
          throw KatexParseException(r'Expected \right after \left body');
        }
        return LeftRightParseNode(
          mode: parser.mode,
          body: body,
          left: delim.text,
          right: right.delim,
          rightColor: right.color,
        );
      },
    ),
  );

  // \middle.
  defineFunction(
    <String>[r'\middle'],
    FunctionSpec(
      type: 'middle',
      numArgs: 1,
      primitive: true,
      handler: (context, args, optArgs) {
        final delim = _checkDelimiter(args[0], context);
        if (context.parser.leftrightDepth == 0) {
          throw KatexParseException(
            r'\middle without preceding \left',
            loc: context.token?.loc,
          );
        }
        return MiddleParseNode(mode: context.parser.mode, delim: delim.text);
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// accent.ts
// ---------------------------------------------------------------------------

// The accents that are NOT stretchy (drawn from a fixed glyph rather than a
// stretchy SVG path). KaTeX uses a regex here, but for our fixed accent-name
// domain exact set membership is equivalent and cheaper.
const Set<String> _nonStretchyAccents = <String>{
  r'\acute',
  r'\grave',
  r'\ddot',
  r'\tilde',
  r'\bar',
  r'\breve',
  r'\check',
  r'\hat',
  r'\vec',
  r'\dot',
  r'\mathring',
};

void _registerAccent() {
  // Math accents.
  defineFunction(
    <String>[
      r'\acute',
      r'\grave',
      r'\ddot',
      r'\tilde',
      r'\bar',
      r'\breve',
      r'\check',
      r'\hat',
      r'\vec',
      r'\dot',
      r'\mathring',
      r'\widecheck',
      r'\widehat',
      r'\widetilde',
      r'\overrightarrow',
      r'\overleftarrow',
      r'\Overrightarrow',
      r'\overleftrightarrow',
      r'\overgroup',
      r'\overlinesegment',
      r'\overleftharpoon',
      r'\overrightharpoon',
    ],
    FunctionSpec(
      type: 'accent',
      numArgs: 1,
      handler: (context, args, optArgs) {
        final base = normalizeArgument(args[0]);
        final isStretchy = !_nonStretchyAccents.contains(context.funcName);
        final isShifty =
            !isStretchy ||
            context.funcName == r'\widehat' ||
            context.funcName == r'\widetilde' ||
            context.funcName == r'\widecheck';
        return AccentParseNode(
          mode: context.parser.mode,
          label: context.funcName,
          isStretchy: isStretchy,
          isShifty: isShifty,
          base: base,
        );
      },
    ),
  );

  // Text-mode accents.
  defineFunction(
    <String>[
      r"\'",
      r'\`',
      r'\^',
      r'\~',
      r'\=',
      r'\u',
      r'\.',
      r'\"',
      r'\c',
      r'\r',
      r'\H',
      r'\v',
      r'\textcircled',
    ],
    FunctionSpec(
      type: 'accent',
      numArgs: 1,
      allowedInText: true,
      argTypes: const <ArgType?>[ArgType.primitive],
      handler: (context, args, optArgs) {
        final base = args[0];
        var mode = context.parser.mode;
        if (mode == ParseMode.math) {
          context.parser.settings.reportNonstrict(
            'mathVsTextAccents',
            "LaTeX's accent ${context.funcName} works only in text mode",
          );
          mode = ParseMode.text;
        }
        return AccentParseNode(
          mode: mode,
          label: context.funcName,
          isStretchy: false,
          isShifty: true,
          base: base,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// accentunder.ts
// ---------------------------------------------------------------------------

void _registerAccentUnder() {
  defineFunction(
    <String>[
      r'\underleftarrow',
      r'\underrightarrow',
      r'\underleftrightarrow',
      r'\undergroup',
      r'\underlinesegment',
      r'\utilde',
    ],
    FunctionSpec(
      type: 'accentUnder',
      numArgs: 1,
      handler: (context, args, optArgs) {
        return AccentUnderParseNode(
          mode: context.parser.mode,
          label: context.funcName,
          base: args[0],
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// font.ts
// ---------------------------------------------------------------------------

const Map<String, String> _fontAliases = <String, String>{
  r'\Bbb': r'\mathbb',
  r'\bold': r'\mathbf',
  r'\frak': r'\mathfrak',
};

void _registerFont() {
  defineFunction(
    <String>[
      r'\mathrm',
      r'\mathit',
      r'\mathbf',
      r'\mathnormal',
      r'\mathsfit',
      r'\mathbb',
      r'\mathcal',
      r'\mathfrak',
      r'\mathscr',
      r'\mathsf',
      r'\mathtt',
      r'\Bbb',
      r'\bold',
      r'\frak',
    ],
    FunctionSpec(
      type: 'font',
      numArgs: 1,
      allowedInArgument: true,
      handler: (context, args, optArgs) {
        final body = normalizeArgument(args[0]);
        final func = _fontAliases[context.funcName] ?? context.funcName;
        return FontParseNode(
          mode: context.parser.mode,
          font: func.substring(1),
          body: body,
        );
      },
    ),
  );

  // \boldsymbol / \bm — produces an mclass wrapping a boldsymbol font.
  defineFunction(
    <String>[r'\boldsymbol', r'\bm'],
    FunctionSpec(
      type: 'mclass',
      numArgs: 1,
      handler: (context, args, optArgs) {
        final body = args[0];
        return MclassParseNode(
          mode: context.parser.mode,
          mclass: _binrelClass(body),
          body: <ParseNode>[
            FontParseNode(
              mode: context.parser.mode,
              font: 'boldsymbol',
              body: body,
            ),
          ],
          isCharacterBox: _isCharacterBox(body),
        );
      },
    ),
  );

  // Old font-changing commands (\rm, \bf, …).
  defineFunction(
    <String>[r'\rm', r'\sf', r'\tt', r'\bf', r'\it', r'\cal'],
    FunctionSpec(
      type: 'font',
      numArgs: 0,
      allowedInText: true,
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final mode = parser.mode;
        final body = parser.parseExpression(
          breakOnInfix: true,
          breakOnTokenText: context.breakOnTokenText,
        );
        return FontParseNode(
          mode: mode,
          font: 'math${context.funcName.substring(1)}',
          body: OrdGroupParseNode(mode: parser.mode, body: body),
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// color.ts
// ---------------------------------------------------------------------------

void _registerColor() {
  defineFunction(
    <String>[r'\textcolor'],
    FunctionSpec(
      type: 'color',
      numArgs: 2,
      allowedInText: true,
      argTypes: const <ArgType?>[ArgType.color, null],
      handler: (context, args, optArgs) {
        final color = _assertColorToken(args[0]).color;
        final body = args[1];
        return ColorParseNode(
          mode: context.parser.mode,
          color: color,
          body: ordargument(body),
        );
      },
    ),
  );

  defineFunction(
    <String>[r'\color'],
    FunctionSpec(
      type: 'color',
      numArgs: 1,
      allowedInText: true,
      argTypes: const <ArgType?>[ArgType.color],
      handler: (context, args, optArgs) {
        final color = _assertColorToken(args[0]).color;
        context.parser.gullet.macros.set(r'\current@color', color);
        final body = context.parser.parseExpression(
          breakOnInfix: true,
          breakOnTokenText: context.breakOnTokenText,
        );
        return ColorParseNode(
          mode: context.parser.mode,
          color: color,
          body: body,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// sizing.ts
// ---------------------------------------------------------------------------

const List<String> _sizeFuncs = <String>[
  r'\tiny',
  r'\sixptsize',
  r'\scriptsize',
  r'\footnotesize',
  r'\small',
  r'\normalsize',
  r'\large',
  r'\Large',
  r'\LARGE',
  r'\huge',
  r'\Huge',
];

void _registerSizing() {
  defineFunction(
    _sizeFuncs,
    FunctionSpec(
      type: 'sizing',
      numArgs: 0,
      allowedInText: true,
      handler: (context, args, optArgs) {
        final body = context.parser.parseExpression(
          breakOnInfix: false,
          breakOnTokenText: context.breakOnTokenText,
        );
        return SizingParseNode(
          mode: context.parser.mode,
          size: _sizeFuncs.indexOf(context.funcName) + 1,
          body: body,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// styling.ts
// ---------------------------------------------------------------------------

const Map<String, MathStyle> _styleMap = <String, MathStyle>{
  'display': MathStyle.display,
  'text': MathStyle.text,
  'script': MathStyle.script,
  'scriptscript': MathStyle.scriptscript,
};

void _registerStyling() {
  defineFunction(
    <String>[
      r'\displaystyle',
      r'\textstyle',
      r'\scriptstyle',
      r'\scriptscriptstyle',
    ],
    FunctionSpec(
      type: 'styling',
      numArgs: 0,
      allowedInText: true,
      primitive: true,
      handler: (context, args, optArgs) {
        final body = context.parser.parseExpression(
          breakOnInfix: true,
          breakOnTokenText: context.breakOnTokenText,
        );
        final funcName = context.funcName;
        final styleName = funcName.substring(1, funcName.length - 5);
        final style = _styleMap[styleName];
        if (style == null) {
          throw KatexParseException('Unknown style: $styleName');
        }
        return StylingParseNode(
          mode: context.parser.mode,
          style: style,
          body: body,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// overline.ts / underline.ts
// ---------------------------------------------------------------------------

void _registerOverlineUnderline() {
  defineFunction(
    <String>[r'\overline'],
    FunctionSpec(
      type: 'overline',
      numArgs: 1,
      handler: (context, args, optArgs) =>
          OverlineParseNode(mode: context.parser.mode, body: args[0]),
    ),
  );

  defineFunction(
    <String>[r'\underline'],
    FunctionSpec(
      type: 'underline',
      numArgs: 1,
      allowedInText: true,
      handler: (context, args, optArgs) =>
          UnderlineParseNode(mode: context.parser.mode, body: args[0]),
    ),
  );
}

// ---------------------------------------------------------------------------
// text.ts
// ---------------------------------------------------------------------------

void _registerText() {
  defineFunction(
    <String>[
      r'\text',
      r'\textrm',
      r'\textsf',
      r'\texttt',
      r'\textnormal',
      r'\textbf',
      r'\textmd',
      r'\textit',
      r'\textup',
      r'\emph',
    ],
    FunctionSpec(
      type: 'text',
      numArgs: 1,
      argTypes: const <ArgType?>[ArgType.text],
      allowedInArgument: true,
      allowedInText: true,
      handler: (context, args, optArgs) {
        return TextParseNode(
          mode: context.parser.mode,
          body: ordargument(args[0]),
          font: context.funcName,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// mclass.ts
// ---------------------------------------------------------------------------

MathClass _binrelClass(ParseNode arg) {
  final atom = arg is OrdGroupParseNode && arg.body.isNotEmpty
      ? arg.body[0]
      : arg;
  if (atom is AtomParseNode &&
      (atom.family == SymbolGroup.bin || atom.family == SymbolGroup.rel)) {
    return atom.family == SymbolGroup.bin ? MathClass.mbin : MathClass.mrel;
  }
  return MathClass.mord;
}

const Map<String, MathClass> _mclassNames = <String, MathClass>{
  r'\mathord': MathClass.mord,
  r'\mathbin': MathClass.mbin,
  r'\mathrel': MathClass.mrel,
  r'\mathopen': MathClass.mopen,
  r'\mathclose': MathClass.mclose,
  r'\mathpunct': MathClass.mpunct,
  r'\mathinner': MathClass.minner,
};

void _registerMclass() {
  defineFunction(
    _mclassNames.keys.toList(),
    FunctionSpec(
      type: 'mclass',
      numArgs: 1,
      primitive: true,
      handler: (context, args, optArgs) {
        final body = args[0];
        return MclassParseNode(
          mode: context.parser.mode,
          mclass: _mclassNames[context.funcName]!,
          body: ordargument(body),
          isCharacterBox: _isCharacterBox(body),
        );
      },
    ),
  );

  // \@binrel.
  defineFunction(
    <String>[r'\@binrel'],
    FunctionSpec(
      type: 'mclass',
      numArgs: 2,
      handler: (context, args, optArgs) {
        return MclassParseNode(
          mode: context.parser.mode,
          mclass: _binrelClass(args[0]),
          body: ordargument(args[1]),
          isCharacterBox: _isCharacterBox(args[1]),
        );
      },
    ),
  );

  // \stackrel / \overset / \underset.
  defineFunction(
    <String>[r'\stackrel', r'\overset', r'\underset'],
    FunctionSpec(
      type: 'mclass',
      numArgs: 2,
      handler: (context, args, optArgs) {
        final baseArg = args[1];
        final shiftedArg = args[0];
        final funcName = context.funcName;
        final mclass = funcName != r'\stackrel'
            ? _binrelClass(baseArg)
            : MathClass.mrel;
        final baseOp = OpParseNode(
          mode: baseArg.mode,
          limits: true,
          alwaysHandleSupSub: true,
          parentIsSupSub: false,
          symbol: false,
          suppressBaseShift: funcName != r'\stackrel',
          body: ordargument(baseArg),
        );
        final supsub = funcName == r'\underset'
            ? SupSubParseNode(
                mode: shiftedArg.mode,
                base: baseOp,
                sub: shiftedArg,
              )
            : SupSubParseNode(
                mode: shiftedArg.mode,
                base: baseOp,
                sup: shiftedArg,
              );
        return MclassParseNode(
          mode: context.parser.mode,
          mclass: mclass,
          body: <ParseNode>[supsub],
          isCharacterBox: _isCharacterBox(supsub),
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// kern.ts — horizontal spacing commands (\kern, \mkern, \hskip, \mskip)
// ---------------------------------------------------------------------------

void _registerKern() {
  defineFunction(
    <String>[r'\kern', r'\mkern', r'\hskip', r'\mskip'],
    FunctionSpec(
      type: 'kern',
      numArgs: 1,
      argTypes: const <ArgType?>[ArgType.size],
      primitive: true,
      allowedInText: true,
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final funcName = context.funcName;
        final size = _assertSize(args[0]);
        if (parser.settings.strict != false) {
          // \mkern, \mskip are the "math" variants (second char is 'm').
          final mathFunction = funcName[1] == 'm';
          final muUnit = size.value.unit == 'mu';
          if (mathFunction) {
            if (!muUnit) {
              parser.settings.reportNonstrict(
                'mathVsTextUnits',
                "LaTeX's $funcName supports only mu units, "
                    'not ${size.value.unit} units',
              );
            }
            if (parser.mode != ParseMode.math) {
              parser.settings.reportNonstrict(
                'mathVsTextUnits',
                "LaTeX's $funcName works only in math mode",
              );
            }
          } else {
            if (muUnit) {
              parser.settings.reportNonstrict(
                'mathVsTextUnits',
                "LaTeX's $funcName doesn't support mu units",
              );
            }
          }
        }
        return KernParseNode(mode: parser.mode, dimension: size.value);
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// relax.ts
// ---------------------------------------------------------------------------

void _registerRelax() {
  defineFunction(
    <String>[r'\relax'],
    FunctionSpec(
      type: 'internal',
      numArgs: 0,
      allowedInText: true,
      allowedInArgument: true,
      handler: (context, args, optArgs) =>
          InternalParseNode(mode: context.parser.mode),
    ),
  );
}

// ---------------------------------------------------------------------------
// environment.ts (\begin / \end)
// ---------------------------------------------------------------------------

void _registerEnvironmentCommands() {
  defineFunction(
    <String>[r'\begin', r'\end'],
    FunctionSpec(
      type: 'environment',
      numArgs: 1,
      argTypes: const <ArgType?>[ArgType.text],
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final nameGroup = args[0];
        if (nameGroup is! OrdGroupParseNode) {
          throw KatexParseException('Invalid environment name');
        }
        final envNameBuf = StringBuffer();
        for (final node in nameGroup.body) {
          envNameBuf.write(_assertTextord(node).text);
        }
        final envName = envNameBuf.toString();

        if (context.funcName == r'\begin') {
          final env = environments[envName];
          if (env == null) {
            throw KatexParseException('No such environment: $envName');
          }
          final parsed = parser.parseEnvironmentArguments(
            '\\begin{$envName}',
            env,
          );
          final envContext = EnvContext(
            mode: parser.mode,
            envName: envName,
            parser: parser,
          );
          final result = env.handler(envContext, parsed.args, parsed.optArgs);
          parser.expect(r'\end', consume: false);
          final end = parser.parseFunction(null, null);
          if (end is! EnvironmentParseNode) {
            throw KatexParseException(r'Expected \end after environment body');
          }
          if (end.name != envName) {
            throw KatexParseException(
              'Mismatch: \\begin{$envName} matched by \\end{${end.name}}',
            );
          }
          return result;
        }

        return EnvironmentParseNode(mode: parser.mode, name: envName);
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// genfrac.ts extras — \above (infix) and \\abovefrac (genfrac variant)
// ---------------------------------------------------------------------------

void _registerGenfracExtras() {
  // \above — infix variant that rewrites into \\abovefrac, carrying a size.
  // (\\abovefrac is a double-backslash internal name; like \\atopfrac it
  // "can't be entered directly" by the user — only \above is public. Matches
  // KaTeX genfrac.ts.)
  defineFunction(
    <String>[r'\above'],
    FunctionSpec(
      type: 'infix',
      numArgs: 1,
      argTypes: const <ArgType?>[ArgType.size],
      infix: true,
      handler: (context, args, optArgs) {
        return InfixParseNode(
          mode: context.parser.mode,
          replaceWith: r'\\abovefrac',
          size: _assertSize(args[0]).value,
          token: context.token?.text,
        );
      },
    ),
  );

  // \\abovefrac — the genfrac produced by \above; takes numer, size, denom.
  defineFunction(
    <String>[r'\\abovefrac'],
    FunctionSpec(
      type: 'genfrac',
      numArgs: 3,
      argTypes: const <ArgType?>[ArgType.math, ArgType.size, ArgType.math],
      handler: (context, args, optArgs) {
        final numer = args[0];
        final barNode = args[1];
        // The middle arg arrives via handleInfixNodes as the original infix
        // node carrying the size; accept either a SizeParseNode or an InfixParseNode.
        final Measurement barSize;
        if (barNode is SizeParseNode) {
          barSize = barNode.value;
        } else if (barNode is InfixParseNode && barNode.size != null) {
          barSize = barNode.size!;
        } else {
          throw KatexParseException(r'\\abovefrac expected a size');
        }
        final denom = args[2];
        final hasBarLine = barSize.number > 0;
        return GenfracParseNode(
          mode: context.parser.mode,
          numer: numer,
          denom: denom,
          continued: false,
          hasBarLine: hasBarLine,
          barSize: barSize,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// mathchoice.ts
// ---------------------------------------------------------------------------

void _registerMathChoice() {
  defineFunction(
    <String>[r'\mathchoice'],
    FunctionSpec(
      type: 'mathchoice',
      numArgs: 4,
      primitive: true,
      handler: (context, args, optArgs) {
        return MathChoiceParseNode(
          mode: context.parser.mode,
          display: ordargument(args[0]),
          text: ordargument(args[1]),
          script: ordargument(args[2]),
          scriptscript: ordargument(args[3]),
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// htmlmathml.ts — \html@mathml (render only the HTML arg in our backend)
// ---------------------------------------------------------------------------

void _registerHtmlMathml() {
  defineFunction(
    <String>[r'\html@mathml'],
    FunctionSpec(
      type: 'htmlmathml',
      numArgs: 2,
      allowedInArgument: true,
      allowedInText: true,
      handler: (context, args, optArgs) {
        return HtmlMathmlParseNode(
          mode: context.parser.mode,
          html: ordargument(args[0]),
          mathml: ordargument(args[1]),
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// html.ts — \htmlClass / \htmlId / \htmlStyle / \htmlData
// ---------------------------------------------------------------------------

void _registerHtml() {
  defineFunction(
    <String>[r'\htmlClass', r'\htmlId', r'\htmlStyle', r'\htmlData'],
    FunctionSpec(
      type: 'html',
      numArgs: 2,
      argTypes: const <ArgType?>[ArgType.raw, null],
      allowedInText: true,
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final funcName = context.funcName;
        final value = _assertRaw(args[0]).string;
        final body = args[1];

        parser.settings.reportNonstrict(
          'htmlExtension',
          'HTML extension is disabled on strict mode',
        );

        final attributes = <String, String>{};
        Map<String, Object?> trustContext;
        switch (funcName) {
          case r'\htmlClass':
            attributes['class'] = value;
            trustContext = <String, Object?>{
              'command': r'\htmlClass',
              'class': value,
            };
          case r'\htmlId':
            attributes['id'] = value;
            trustContext = <String, Object?>{
              'command': r'\htmlId',
              'id': value,
            };
          case r'\htmlStyle':
            attributes['style'] = value;
            trustContext = <String, Object?>{
              'command': r'\htmlStyle',
              'style': value,
            };
          case r'\htmlData':
            final data = value.split(',');
            for (final item in data) {
              final firstEquals = item.indexOf('=');
              if (firstEquals < 0) {
                throw KatexParseException(
                  "\\htmlData key/value '$item' missing equals sign",
                );
              }
              final key = item.substring(0, firstEquals);
              final v = item.substring(firstEquals + 1);
              attributes['data-${key.trim()}'] = v;
            }
            trustContext = <String, Object?>{
              'command': r'\htmlData',
              'attributes': attributes,
            };
          default:
            throw KatexParseException('Unrecognized html command');
        }

        if (!parser.settings.isTrusted(trustContext)) {
          return parser.formatUnsupportedCmd(funcName);
        }
        return HtmlParseNode(
          mode: parser.mode,
          attributes: attributes,
          body: ordargument(body),
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// href.ts — \href / \url
// ---------------------------------------------------------------------------

void _registerHref() {
  defineFunction(
    <String>[r'\href'],
    FunctionSpec(
      type: 'href',
      numArgs: 2,
      argTypes: const <ArgType?>[ArgType.url, null],
      allowedInText: true,
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final body = args[1];
        final href = _assertUrl(args[0]).string;
        if (!parser.settings.isTrusted(<String, Object?>{
          'command': r'\href',
          'url': href,
        })) {
          return parser.formatUnsupportedCmd(r'\href');
        }
        return HrefParseNode(
          mode: parser.mode,
          href: href,
          body: ordargument(body),
        );
      },
    ),
  );

  defineFunction(
    <String>[r'\url'],
    FunctionSpec(
      type: 'href',
      numArgs: 1,
      argTypes: const <ArgType?>[ArgType.url],
      allowedInText: true,
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final href = _assertUrl(args[0]).string;
        if (!parser.settings.isTrusted(<String, Object?>{
          'command': r'\url',
          'url': href,
        })) {
          return parser.formatUnsupportedCmd(r'\url');
        }
        final chars = <ParseNode>[];
        for (var i = 0; i < href.length; i++) {
          var c = href[i];
          if (c == '~') {
            c = r'\textasciitilde';
          }
          chars.add(TextOrdParseNode(mode: ParseMode.text, text: c));
        }
        final bodyNode = TextParseNode(
          mode: parser.mode,
          body: chars,
          font: r'\texttt',
        );
        return HrefParseNode(
          mode: parser.mode,
          href: href,
          body: ordargument(bodyNode),
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// phantom.ts — \phantom / \vphantom (\hphantom is a macro)
// ---------------------------------------------------------------------------

void _registerPhantom() {
  defineFunction(
    <String>[r'\phantom'],
    FunctionSpec(
      type: 'phantom',
      numArgs: 1,
      allowedInText: true,
      handler: (context, args, optArgs) {
        return PhantomParseNode(
          mode: context.parser.mode,
          body: ordargument(args[0]),
        );
      },
    ),
  );

  defineFunction(
    <String>[r'\vphantom'],
    FunctionSpec(
      type: 'vphantom',
      numArgs: 1,
      allowedInText: true,
      handler: (context, args, optArgs) {
        return VphantomParseNode(mode: context.parser.mode, body: args[0]);
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// smash.ts
// ---------------------------------------------------------------------------

void _registerSmash() {
  defineFunction(
    <String>[r'\smash'],
    FunctionSpec(
      type: 'smash',
      numArgs: 1,
      numOptionalArgs: 1,
      allowedInText: true,
      handler: (context, args, optArgs) {
        var smashHeight = false;
        var smashDepth = false;
        final tbArg = optArgs[0];
        if (tbArg is OrdGroupParseNode) {
          for (final node in tbArg.body) {
            final letter = node is SymbolParseNode ? node.text : '';
            if (letter == 't') {
              smashHeight = true;
            } else if (letter == 'b') {
              smashDepth = true;
            } else {
              smashHeight = false;
              smashDepth = false;
              break;
            }
          }
        } else {
          smashHeight = true;
          smashDepth = true;
        }
        return SmashParseNode(
          mode: context.parser.mode,
          body: args[0],
          smashHeight: smashHeight,
          smashDepth: smashDepth,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// lap.ts — \mathllap / \mathrlap / \mathclap (\llap/\rlap/\clap are macros)
// ---------------------------------------------------------------------------

void _registerLap() {
  defineFunction(
    <String>[r'\mathllap', r'\mathrlap', r'\mathclap'],
    FunctionSpec(
      type: 'lap',
      numArgs: 1,
      allowedInText: true,
      handler: (context, args, optArgs) {
        return LapParseNode(
          mode: context.parser.mode,
          alignment: switch (context.funcName) {
            r'\mathllap' => LapAlignment.left,
            r'\mathrlap' => LapAlignment.right,
            _ => LapAlignment.center,
          },
          body: args[0],
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// horizBrace.ts — \overbrace / \underbrace / \overbracket / \underbracket
// ---------------------------------------------------------------------------

void _registerHorizBrace() {
  defineFunction(
    <String>[r'\overbrace', r'\underbrace', r'\overbracket', r'\underbracket'],
    FunctionSpec(
      type: 'horizBrace',
      numArgs: 1,
      handler: (context, args, optArgs) {
        return HorizBraceParseNode(
          mode: context.parser.mode,
          label: context.funcName,
          isOver: context.funcName.contains(r'\over'),
          base: args[0],
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// arrow.ts — \xrightarrow & friends
// ---------------------------------------------------------------------------

void _registerXArrow() {
  defineFunction(
    <String>[
      r'\xleftarrow',
      r'\xrightarrow',
      r'\xLeftarrow',
      r'\xRightarrow',
      r'\xleftrightarrow',
      r'\xLeftrightarrow',
      r'\xhookleftarrow',
      r'\xhookrightarrow',
      r'\xmapsto',
      r'\xrightharpoondown',
      r'\xrightharpoonup',
      r'\xleftharpoondown',
      r'\xleftharpoonup',
      r'\xrightleftharpoons',
      r'\xleftrightharpoons',
      r'\xlongequal',
      r'\xtwoheadrightarrow',
      r'\xtwoheadleftarrow',
      r'\xtofrom',
      // mhchem extension support.
      r'\xrightleftarrows',
      r'\xrightequilibrium',
      r'\xleftequilibrium',
      // {CD} environment support.
      r'\\cdrightarrow',
      r'\\cdleftarrow',
      r'\\cdlongequal',
    ],
    FunctionSpec(
      type: 'xArrow',
      numArgs: 1,
      numOptionalArgs: 1,
      handler: (context, args, optArgs) {
        return XArrowParseNode(
          mode: context.parser.mode,
          label: context.funcName,
          body: args[0],
          below: optArgs[0],
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// cd.ts — internal \cdleft / \cdright / \cdparent, for `{CD}` labels
// next to vertical arrows. Not for general use.
// ---------------------------------------------------------------------------

void _registerCd() {
  defineFunction(
    <String>[r'\\cdleft', r'\\cdright'],
    FunctionSpec(
      type: 'cdlabel',
      numArgs: 1,
      handler: (context, args, optArgs) {
        return CdLabelParseNode(
          mode: context.parser.mode,
          side: context.funcName == r'\\cdleft'
              ? CdLabelSide.left
              : CdLabelSide.right,
          label: args[0],
        );
      },
    ),
  );
  defineFunction(
    <String>[r'\\cdparent'],
    FunctionSpec(
      type: 'cdlabelparent',
      numArgs: 1,
      handler: (context, args, optArgs) {
        return CdParentParseNode(mode: context.parser.mode, fragment: args[0]);
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// def.ts — \global \long \def \gdef \edef \xdef \let \futurelet
// ---------------------------------------------------------------------------

const Map<String, String> _globalMap = <String, String>{
  r'\global': r'\global',
  r'\long': r'\\globallong',
  r'\\globallong': r'\\globallong',
  r'\def': r'\gdef',
  r'\gdef': r'\gdef',
  r'\edef': r'\xdef',
  r'\xdef': r'\xdef',
  r'\let': r'\\globallet',
  r'\futurelet': r'\\globalfuture',
};

final RegExp _controlSequenceForbidden = RegExp(r'^(?:[\\{}$&#^_]|EOF)$');

String _checkControlSequence(Token tok) {
  final name = tok.text;
  if (_controlSequenceForbidden.hasMatch(name)) {
    throw KatexParseException('Expected a control sequence', loc: tok.loc);
  }
  return name;
}

Token _getRHS(MacroExpander gullet) {
  var tok = gullet.popToken();
  if (tok.text == '=') {
    // consume optional equals
    tok = gullet.popToken();
    if (tok.text == ' ') {
      // consume one optional space
      tok = gullet.popToken();
    }
  }
  return tok;
}

void _letCommand(
  Parser parser,
  String name,
  Token tok, {
  required bool global,
}) {
  final gullet = parser.gullet;
  var macro = gullet.macros.get(tok.text);
  if (macro == null) {
    // don't expand it later even if a macro with the same name is defined.
    tok.noexpand = true;
    macro = MacroExpansion(
      tokens: <Token>[tok],
      numArgs: 0,
      unexpandable: !gullet.isExpandable(tok.text),
    );
  }
  gullet.macros.set(name, macro, global: global);
}

void _registerDef() {
  // <prefix> -> \global | \long
  defineFunction(
    <String>[r'\global', r'\long', r'\\globallong'],
    FunctionSpec(
      type: 'internal',
      numArgs: 0,
      allowedInText: true,
      handler: (context, args, optArgs) {
        final parser = context.parser..consumeSpaces();
        final token = parser.fetch();
        if (_globalMap.containsKey(token.text)) {
          // KaTeX doesn't have \par, so ignore \long.
          if (context.funcName == r'\global' ||
              context.funcName == r'\\globallong') {
            token.text = _globalMap[token.text]!;
          }
          final fn = parser.parseFunction(null, null);
          if (fn is! InternalParseNode) {
            throw KatexParseException(
              'Invalid token after macro prefix',
              loc: token.loc,
            );
          }
          return fn;
        }
        throw KatexParseException(
          'Invalid token after macro prefix',
          loc: token.loc,
        );
      },
    ),
  );

  // <definition> -> \def | \gdef | \edef | \xdef
  defineFunction(
    <String>[r'\def', r'\gdef', r'\edef', r'\xdef'],
    FunctionSpec(
      type: 'internal',
      numArgs: 0,
      allowedInText: true,
      primitive: true,
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final gullet = parser.gullet;
        final funcName = context.funcName;
        var tok = gullet.popToken();
        final name = tok.text;
        if (_controlSequenceForbidden.hasMatch(name)) {
          throw KatexParseException(
            'Expected a control sequence',
            loc: tok.loc,
          );
        }

        var numArgs = 0;
        Token? insert;
        final delimiters = <List<String>>[<String>[]];
        // <parameter text> contains no braces.
        while (gullet.future().text != '{') {
          tok = gullet.popToken();
          if (tok.text == '#') {
            // A trailing `#{` inserts `{` at both ends.
            if (gullet.future().text == '{') {
              insert = gullet.future();
              delimiters[numArgs].add('{');
              break;
            }
            tok = gullet.popToken();
            if (!RegExp(r'^[1-9]$').hasMatch(tok.text)) {
              throw KatexParseException(
                'Invalid argument number "${tok.text}"',
              );
            }
            if (int.parse(tok.text) != numArgs + 1) {
              throw KatexParseException(
                'Argument number "${tok.text}" out of order',
              );
            }
            numArgs++;
            delimiters.add(<String>[]);
          } else if (tok.text == 'EOF') {
            throw KatexParseException('Expected a macro definition');
          } else {
            delimiters[numArgs].add(tok.text);
          }
        }
        // replacement text, enclosed in '{' and '}' and properly nested.
        var tokens = gullet.consumeArg().tokens;
        if (insert != null) {
          tokens.insert(0, insert);
        }
        if (funcName == r'\edef' || funcName == r'\xdef') {
          tokens = gullet.expandTokens(tokens);
          tokens = tokens.reversed.toList(); // to fit in with stack order
        }
        gullet.macros.set(
          name,
          MacroExpansion(
            tokens: tokens,
            numArgs: numArgs,
            delimiters: delimiters,
          ),
          global: funcName == _globalMap[funcName],
        );
        return InternalParseNode(mode: parser.mode);
      },
    ),
  );

  // <let assignment> -> \let | \\globallet
  defineFunction(
    <String>[r'\let', r'\\globallet'],
    FunctionSpec(
      type: 'internal',
      numArgs: 0,
      allowedInText: true,
      primitive: true,
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final name = _checkControlSequence(parser.gullet.popToken());
        parser.gullet.consumeSpaces();
        final tok = _getRHS(parser.gullet);
        _letCommand(
          parser,
          name,
          tok,
          global: context.funcName == r'\\globallet',
        );
        return InternalParseNode(mode: parser.mode);
      },
    ),
  );

  // \futurelet | \\globalfuture
  defineFunction(
    <String>[r'\futurelet', r'\\globalfuture'],
    FunctionSpec(
      type: 'internal',
      numArgs: 0,
      allowedInText: true,
      primitive: true,
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final name = _checkControlSequence(parser.gullet.popToken());
        final middle = parser.gullet.popToken();
        final tok = parser.gullet.popToken();
        _letCommand(
          parser,
          name,
          tok,
          global: context.funcName == r'\\globalfuture',
        );
        parser.gullet
          ..pushToken(tok)
          ..pushToken(middle);
        return InternalParseNode(mode: parser.mode);
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// char.ts — \@char (the function backing the \char macro)
// ---------------------------------------------------------------------------

void _registerChar() {
  defineFunction(
    <String>[r'\@char'],
    FunctionSpec(
      type: 'textord',
      numArgs: 1,
      allowedInText: true,
      handler: (context, args, optArgs) {
        final arg = args[0];
        if (arg is! OrdGroupParseNode) {
          throw KatexParseException(r'\@char expected a grouped argument');
        }
        final numberBuf = StringBuffer();
        for (final node in arg.body) {
          numberBuf.write(_assertTextord(node).text);
        }
        final numberStr = numberBuf.toString();
        final code = int.tryParse(numberStr);
        final String text;
        if (code == null) {
          throw KatexParseException(
            '\\@char has non-numeric argument $numberStr',
          );
        } else if (code < 0 || code >= 0x10ffff) {
          throw KatexParseException(
            '\\@char with invalid code point $numberStr',
          );
        } else if (code <= 0xffff) {
          text = String.fromCharCode(code);
        } else {
          // Astral code point; split into surrogate halves.
          final c = code - 0x10000;
          text = String.fromCharCodes(<int>[
            (c >> 10) + 0xd800,
            (c & 0x3ff) + 0xdc00,
          ]);
        }
        return TextOrdParseNode(mode: context.parser.mode, text: text);
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// verb.ts — \verb (\verb is parsed directly in the Parser; this is the fallback)
// ---------------------------------------------------------------------------

void _registerVerb() {
  defineFunction(
    <String>[r'\verb'],
    FunctionSpec(
      type: 'verb',
      numArgs: 0,
      allowedInText: true,
      handler: (context, args, optArgs) {
        // \verb and \verb* are handled directly in the Parser. Reaching here
        // means the two delimiters failed to match in the Lexer's regex.
        throw KatexParseException(
          r'\verb ended by end of line instead of matching delimiter',
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// raisebox.ts
// ---------------------------------------------------------------------------

void _registerRaiseBox() {
  defineFunction(
    <String>[r'\raisebox'],
    FunctionSpec(
      type: 'raisebox',
      numArgs: 2,
      argTypes: const <ArgType?>[ArgType.size, ArgType.hbox],
      allowedInText: true,
      handler: (context, args, optArgs) {
        final amount = _assertSize(args[0]).value;
        return RaiseBoxParseNode(
          mode: context.parser.mode,
          dy: amount,
          body: args[1],
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// vcenter.ts
// ---------------------------------------------------------------------------

void _registerVcenter() {
  defineFunction(
    <String>[r'\vcenter'],
    FunctionSpec(
      type: 'vcenter',
      numArgs: 1,
      argTypes: const <ArgType?>[null],
      handler: (context, args, optArgs) {
        return VcenterParseNode(mode: context.parser.mode, body: args[0]);
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// pmb.ts
// ---------------------------------------------------------------------------

void _registerPmb() {
  defineFunction(
    <String>[r'\pmb'],
    FunctionSpec(
      type: 'pmb',
      numArgs: 1,
      allowedInText: true,
      handler: (context, args, optArgs) {
        return PmbParseNode(
          mode: context.parser.mode,
          mclass: _binrelClass(args[0]),
          body: ordargument(args[0]),
        );
      },
    ),
  );
}

// Mirrors KaTeX `mclass.binrelClass`.
// ---------------------------------------------------------------------------
// hbox.ts — \hbox (compatibility with \vcenter)
// ---------------------------------------------------------------------------

void _registerHbox() {
  defineFunction(
    <String>[r'\hbox'],
    FunctionSpec(
      type: 'hbox',
      numArgs: 1,
      argTypes: const <ArgType?>[ArgType.text],
      allowedInText: true,
      primitive: true,
      handler: (context, args, optArgs) {
        return HboxParseNode(
          mode: context.parser.mode,
          body: ordargument(args[0]),
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// rule.ts
// ---------------------------------------------------------------------------

void _registerRule() {
  defineFunction(
    <String>[r'\rule'],
    FunctionSpec(
      type: 'rule',
      numArgs: 2,
      numOptionalArgs: 1,
      allowedInText: true,
      argTypes: const <ArgType?>[ArgType.size, ArgType.size, ArgType.size],
      handler: (context, args, optArgs) {
        final shift = optArgs[0];
        final width = _assertSize(args[0]);
        final height = _assertSize(args[1]);
        return RuleParseNode(
          mode: context.parser.mode,
          width: width.value,
          height: height.value,
          shift: shift == null ? null : _assertSize(shift).value,
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// math.ts — `$`/`\(` switch text mode back to math; `\)`/`\]` guard mismatches.
// Needed by `\boxed` (its macro body is `\fbox{$\displaystyle{#1}$}`) and any
// `$...$` nested inside a text-mode group (`\text`, `\hbox`, `\fbox`, …).
// ---------------------------------------------------------------------------

void _registerMath() {
  // Switching from text mode back to math mode.
  defineFunction(
    <String>[r'\(', r'$'],
    FunctionSpec(
      type: 'styling',
      numArgs: 0,
      allowedInText: true,
      allowedInMath: false,
      handler: (context, args, optArgs) {
        final parser = context.parser;
        final outerMode = parser.mode;
        parser.switchMode(ParseMode.math);
        final close = context.funcName == r'\(' ? r'\)' : r'$';
        final body = parser.parseExpression(
          breakOnInfix: false,
          breakOnTokenText: close,
        );
        parser
          ..expect(close)
          ..switchMode(outerMode);
        return StylingParseNode(
          mode: parser.mode,
          style: MathStyle.text,
          resetFont: true,
          body: body,
        );
      },
    ),
  );

  // Check for extra closing math delimiters.
  defineFunction(
    <String>[r'\)', r'\]'],
    FunctionSpec(
      type: 'text',
      numArgs: 0,
      allowedInText: true,
      allowedInMath: false,
      handler: (context, args, optArgs) {
        throw KatexParseException('Mismatched ${context.funcName}');
      },
    ),
  );
}

RawParseNode _assertRaw(ParseNode node) => assertNodeType(node, 'raw');

// \url / \href arg (ArgType.url) is delivered as a RawParseNode carrying the URL
// string (KaTeX uses a dedicated url node; the string is all we need here).
RawParseNode _assertUrl(ParseNode node) => _assertRaw(node);
