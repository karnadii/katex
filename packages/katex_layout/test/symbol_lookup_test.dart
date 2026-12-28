import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';

/// Tests for the public symbol-group lookup helpers ([symbolGroup] and
/// [symbolsInGroup]), which let consumers read a symbol's [SymbolGroup] without
/// reaching into the generated symbol table under `src/`.
void main() {
  group('symbolGroup', () {
    test('binary operator + is bin in math mode', () {
      expect(symbolGroup(ParseMode.math, '+'), SymbolGroup.bin);
    });

    test(r'\cdot is bin in math mode', () {
      expect(symbolGroup(ParseMode.math, r'\cdot'), SymbolGroup.bin);
    });

    test('digit 7 is textord in math mode', () {
      expect(symbolGroup(ParseMode.math, '7'), SymbolGroup.textord);
    });

    test(r'Greek letter \alpha is mathord in math mode', () {
      expect(symbolGroup(ParseMode.math, r'\alpha'), SymbolGroup.mathord);
    });

    test('relation = is rel in math mode', () {
      expect(symbolGroup(ParseMode.math, '='), SymbolGroup.rel);
    });

    test('a letter is mathord in math, textord in text', () {
      expect(symbolGroup(ParseMode.math, 'A'), SymbolGroup.mathord);
      expect(symbolGroup(ParseMode.text, 'A'), SymbolGroup.textord);
    });

    test('an unknown symbol returns null', () {
      expect(symbolGroup(ParseMode.math, r'\thisIsNotASymbol'), isNull);
    });
  });

  group('symbolsInGroup', () {
    test('math bin group contains + and \\cdot', () {
      final bins = symbolsInGroup(ParseMode.math, SymbolGroup.bin);
      expect(bins, contains('+'));
      expect(bins, contains(r'\cdot'));
    });

    test('math textord group contains a digit', () {
      final textords = symbolsInGroup(ParseMode.math, SymbolGroup.textord);
      expect(textords, contains('7'));
    });

    test('groups do not leak into each other', () {
      final bins = symbolsInGroup(ParseMode.math, SymbolGroup.bin);
      final textords = symbolsInGroup(ParseMode.math, SymbolGroup.textord);
      expect(bins, isNot(contains('7')));
      expect(textords, isNot(contains('+')));
      expect(bins.intersection(textords), isEmpty);
    });

    test('every member resolves back to the same group', () {
      for (final group in SymbolGroup.values) {
        for (final symbol in symbolsInGroup(ParseMode.math, group)) {
          expect(symbolGroup(ParseMode.math, symbol), group, reason: symbol);
        }
      }
    });

    test('the returned set is unmodifiable', () {
      final bins = symbolsInGroup(ParseMode.math, SymbolGroup.bin);
      expect(() => bins.add('not-a-symbol'), throwsUnsupportedError);
    });
  });
}
