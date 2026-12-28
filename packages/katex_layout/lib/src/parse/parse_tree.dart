/// Top-level parse entry point — a Dart port of KaTeX's `parseTree.ts`.
library;

import 'package:katex_layout/src/ast/parse_node.dart';
import 'package:katex_layout/src/parse/parse_error.dart';
import 'package:katex_layout/src/parse/parser.dart';
import 'package:katex_layout/src/parse/settings.dart';
import 'package:katex_layout/src/parse/token.dart';
import 'package:katex_layout/src/types.dart';

/// Parses [tex] with [settings] and returns the parse-node AST.
///
/// Faithful port of KaTeX's `parseTree`, including the `\tag`/`\df@tag`
/// wrapping path: a top-level `\tag{…}` wraps the whole formula in a
/// [TagParseNode], and tags outside display equations are a parse error. The
/// cleanup of color/tag macros is preserved so repeated calls don't leak
/// state.
List<ParseNode> parseTree(String tex, Settings settings) {
  final parser = Parser(tex, settings);

  // Blank out any \df@tag to avoid spurious "Duplicate \tag" errors.
  parser.gullet.macros.current.remove(r'\df@tag');

  final tree = parser.parse();

  // Prevent a color definition from persisting between calls.
  parser.gullet.macros.current
    ..remove(r'\current@color')
    ..remove(r'\color');

  // If the input used \tag, it set the \df@tag macro to the tag.
  // In this case, separately parse the tag and wrap the tree.
  if (parser.gullet.macros.get(r'\df@tag') != null) {
    if (!settings.displayMode) {
      if (settings.preserveInlineTags) {
        // A lossless editor keeps inline `\tag` documents loadable: return
        // the formula tree unchanged and let the caller preserve the dropped
        // `\tag{…}` as verbatim source.
        parser.gullet.macros.current.remove(r'\df@tag');
        return tree;
      }
      throw KatexParseException(r'\tag works only in display equations');
    }
    return [
      TagParseNode(
        mode: ParseMode.text,
        body: tree,
        tag: parser.subparse([Token(r'\df@tag')]),
      ),
    ];
  }

  return tree;
}

/// A tree that shows [tex] itself in [color], for input that cannot be parsed.
///
/// KaTeX's `renderError` does the same with an HTML span.
List<ParseNode> errorTree(String tex, String color) => [
  ColorParseNode(
    mode: ParseMode.math,
    color: color,
    body: [
      TextParseNode(
        mode: ParseMode.math,
        body: [
          for (final rune in tex.trim().runes)
            if (_isWhitespace(rune))
              const SpacingParseNode(mode: ParseMode.text, text: ' ')
            else
              TextOrdParseNode(
                mode: ParseMode.text,
                text: String.fromCharCode(rune),
              ),
        ],
      ),
    ],
  ),
];

bool _isWhitespace(int rune) => rune == 0x20 || rune >= 0x09 && rune <= 0x0d;
