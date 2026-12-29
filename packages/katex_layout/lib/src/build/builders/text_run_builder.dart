/// Finds the characters KaTeX has no glyphs for and builds them as whole
/// shaped runs. The box-tree counterpart of KaTeX's
/// `buildCommon.tryCombineChars`; see `text_run.dart` for the reasons.
library;

import 'package:katex_layout/src/ast/parse_node.dart';
import 'package:katex_layout/src/box/box_node.dart';
import 'package:katex_layout/src/build/build_common.dart';
import 'package:katex_layout/src/build/build_expression.dart';
import 'package:katex_layout/src/build/options.dart';
import 'package:katex_layout/src/build/text_run.dart';
import 'package:katex_layout/src/font/font_metrics.dart';
import 'package:katex_layout/src/font/font_types.dart';
import 'package:katex_layout/src/symbols/symbols.dart';
import 'package:katex_layout/src/symbols/unicode_symbols.dart';

/// Shapes verbatim text as a unit when the typewriter font lacks a glyph.
BoxNode buildVerbatimRun(String text, Options options) {
  final characters = [_Character(text, isDrawnByKatex: false)];
  return buildTextRun(
    TextRun._(0, 1, characters, rtl: _startsRtl(characters)),
    options.withTextFontFamily('texttt'),
  );
}

/// Neighbouring characters of an expression that are drawn as one string.
class TextRun {
  TextRun._(this.start, this.end, this._characters, {required this.rtl});

  /// The index of the first parse node of the run.
  final int start;

  /// The index after the last parse node of the run.
  final int end;

  /// Whether the text reads from right to left.
  final bool rtl;

  final List<_Character> _characters;
}

/// One text-mode character of an expression.
class _Character {
  const _Character(this.text, {required this.isDrawnByKatex, this.sourceId});

  final String text;
  final bool isDrawnByKatex;
  final Object? sourceId;

  bool get isSpace => text == ' ' || text == '\u00a0';
}

/// The runs of [expression], in order.
///
/// Characters KaTeX draws itself stay out, so text in KaTeX's own letters is
/// built exactly as before, with two exceptions:
///
///  * Text with a right-to-left letter becomes one run from the first word to
///    the last. The order of its words, numbers and punctuation is decided
///    over the whole text, not piece by piece.
///  * KaTeX has some Greek capitals. Next to other Greek letters they join the
///    run, so a word is not set in two fonts.
List<TextRun> findTextRuns(List<ParseNode> expression, Options options) {
  final runs = <TextRun>[];
  var i = 0;
  while (i < expression.length) {
    final start = i;
    final characters = <_Character>[];
    var isDrawnByKatex = true;
    while (i < expression.length) {
      final character = _characterOf(expression[i], options);
      if (character == null) break;
      characters.add(character);
      isDrawnByKatex = isDrawnByKatex && character.isDrawnByKatex;
      i++;
    }
    if (characters.isEmpty) {
      i++;
    } else if (!isDrawnByKatex) {
      _splitIntoRuns(characters, start, runs);
    }
  }
  return runs;
}

void _splitIntoRuns(
  List<_Character> characters,
  int offset,
  List<TextRun> runs,
) {
  if (characters.any((c) => c.text.runes.any(isRtl))) {
    // The outer spaces stay where the formula has them: in `\text{אם }x` the
    // space belongs between the word and the x.
    final first = characters.indexWhere((c) => !c.isSpace);
    final end = characters.lastIndexWhere((c) => !c.isSpace) + 1;
    final text = characters.sublist(first, end);
    runs.add(
      TextRun._(offset + first, offset + end, text, rtl: _startsRtl(text)),
    );
    return;
  }

  final isInRun = [for (final c in characters) !c.isDrawnByKatex];
  // A variation selector or enclosing mark must stay with its base.
  for (var i = characters.length - 1; i > 0; i--) {
    if (isInRun[i] && _mark.hasMatch(characters[i].text)) {
      isInRun[i - 1] = true;
    }
  }
  void joinGreek(int index, int neighbour) {
    if (isInRun[neighbour] &&
        _isGreek(characters[neighbour]) &&
        _isGreek(characters[index])) {
      isInRun[index] = true;
    }
  }

  for (var i = 1; i < characters.length; i++) {
    joinGreek(i, i - 1);
  }
  for (var i = characters.length - 2; i >= 0; i--) {
    joinGreek(i, i + 1);
  }

  var start = 0;
  while (start < characters.length) {
    if (!isInRun[start]) {
      start++;
      continue;
    }
    var end = start + 1;
    while (end < characters.length && isInRun[end]) {
      end++;
    }
    runs.add(
      TextRun._(
        offset + start,
        offset + end,
        characters.sublist(start, end),
        rtl: false,
      ),
    );
    start = end;
  }
}

/// Whether the first letter of [characters] is right-to-left, which sets the
/// direction of the whole text (rules P2 and P3 of the Unicode bidirectional
/// algorithm).
bool _startsRtl(List<_Character> characters) {
  for (final character in characters) {
    for (final rune in character.text.runes) {
      if (isRtl(rune)) return true;
      if (_letter.hasMatch(String.fromCharCode(rune))) return false;
    }
  }
  return false;
}

final RegExp _mark = RegExp(r'^\p{M}', unicode: true);
final RegExp _letter = RegExp(r'\p{L}', unicode: true);

bool _isGreek(_Character character) {
  final rune = character.text.runes.first;
  return rune >= 0x370 && rune <= 0x3ff || rune >= 0x1f00 && rune <= 0x1fff;
}

/// The character [node] stands for, or `null` when it is not plain text.
_Character? _characterOf(ParseNode node, Options options) {
  switch (node) {
    case HtmlParseNode(:final attributes, body: [final inner])
        when attributes.length == 1 && attributes.containsKey('id'):
      final character = _characterOf(inner, options);
      return character == null
          ? null
          : _Character(
              character.text,
              isDrawnByKatex: character.isDrawnByKatex,
              sourceId: attributes['id'],
            );
    case SpacingParseNode(mode: ParseMode.text, :final text):
      return switch (text) {
        ' ' ||
        r'\ ' ||
        r'\space' => const _Character(' ', isDrawnByKatex: true),
        '~' ||
        r'\nobreakspace' => const _Character('\u00a0', isDrawnByKatex: true),
        _ => null,
      };
    case TextOrdParseNode(mode: ParseMode.text, :final text) ||
        AtomParseNode(mode: ParseMode.text, :final text):
      final symbol = Symbols.lookup(ParseMode.text, text);
      final shown = symbol?.replace ?? text;
      // A command without a character of its own.
      if (shown.isEmpty || shown.length > 1 && shown.startsWith(r'\')) {
        return null;
      }
      return _Character(
        shown,
        isDrawnByKatex: symbol != null || _hasTextGlyph(shown, options),
      );
    // A letter such as `é`, which the parser took apart. KaTeX puts it
    // together again, but right-to-left text needs it back as a character.
    case AccentParseNode(mode: ParseMode.text, :final label, :final base):
      final mark = _marksByCommand[label];
      final letter = _characterOf(_onlyChild(base), options);
      return mark == null || letter == null
          ? null
          : _Character(
              '${letter.text}$mark',
              isDrawnByKatex: letter.isDrawnByKatex,
            );
    default:
      return null;
  }
}

ParseNode _onlyChild(ParseNode node) => switch (node) {
  OrdGroupParseNode(body: [final child]) => _onlyChild(child),
  _ => node,
};

final Map<String, String> _marksByCommand = {
  for (final MapEntry(key: mark, value: accent) in unicodeAccents.entries)
    accent.text: mark,
};

/// Whether `makeOrd` finds a glyph for [text], and not just a size.
bool _hasTextGlyph(String text, Options options) {
  final runes = text.runes;
  if (runes.length != 1) return false;
  final rune = runes.first;
  return hasGlyph(rune, _fontNameOf(options)) ||
      hasGlyph(
        rune,
        retrieveTextFontName('textrm', options.fontWeight, options.fontShape),
      );
}

/// The KaTeX font that text set under [options] uses first.
String _fontNameOf(Options options) {
  final mathFont = fontMap[options.font];
  if (mathFont != null) return mathFont.fontName;
  return retrieveTextFontName(
    options.fontFamily.isEmpty ? 'textrm' : options.fontFamily,
    options.fontWeight,
    options.fontShape,
  );
}

/// Builds [run] as one box, sized by the measurer of [options].
BoxNode buildTextRun(TextRun run, Options options) {
  final text = StringBuffer();
  final sources = <TextRunSource>[];
  for (final character in run._characters) {
    final start = text.length;
    text.write(character.text);
    if (character.sourceId case final id?) {
      sources.add(TextRunSource(id, start, text.length));
    }
  }
  final font = _runFont(options);
  final metrics = options.measureTextRun(
    TextRunRequest('$text', font: font, rtl: run.rtl),
  );
  final size = options.sizeMultiplier;
  return withAtomClass(
    TextRunNode(
      text: '$text',
      width: metrics.width * size,
      height: metrics.height * size,
      depth: metrics.depth * size,
      size: size,
      rtl: run.rtl,
      font: font,
      sources: sources,
    ),
    'mord',
    extraClasses: options.style.isTight() ? const ['mtight'] : const [],
    options: options,
  );
}

KatexFont _runFont(Options options) {
  final name = _fontNameOf(options);
  // Some combinations, such as bold italic sans serif, have no font file.
  return hasGlyph(0x41, name)
      ? fontFromName(name)
      : const KatexFont(KatexFontFamily.main, KatexFontVariant.regular);
}
