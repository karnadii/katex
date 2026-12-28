import 'package:katex_layout/katex_layout.dart';
import 'package:test/test.dart';

/// Tests for the public symbol-group lookup helpers ([symbolGroup] and
/// [symbolsInGroup]), which let consumers read a symbol's [Group] without
/// reaching into the generated symbol table under `src/`.
void main() {
  group('symbolGroup', () {
    test('binary operator + is bin in math mode', () {
      expect(symbolGroup(Mode.math, '+'), Group.bin);
    });

    test(r'\cdot is bin in math mode', () {
      expect(symbolGroup(Mode.math, r'\cdot'), Group.bin);
    });

    test('digit 7 is textord in math mode', () {
      expect(symbolGroup(Mode.math, '7'), Group.textord);
    });

    test(r'Greek letter \alpha is mathord in math mode', () {
      expect(symbolGroup(Mode.math, r'\alpha'), Group.mathord);
    });

    test('relation = is rel in math mode', () {
      expect(symbolGroup(Mode.math, '='), Group.rel);
    });

    test('a letter is mathord in math, textord in text', () {
      expect(symbolGroup(Mode.math, 'A'), Group.mathord);
      expect(symbolGroup(Mode.text, 'A'), Group.textord);
    });

    test('an unknown symbol returns null', () {
      expect(symbolGroup(Mode.math, r'\thisIsNotASymbol'), isNull);
    });
  });

  group('symbolsInGroup', () {
    test('math bin group contains + and \\cdot', () {
      final bins = symbolsInGroup(Mode.math, Group.bin);
      expect(bins, contains('+'));
      expect(bins, contains(r'\cdot'));
    });

    test('math textord group contains a digit', () {
      final textords = symbolsInGroup(Mode.math, Group.textord);
      expect(textords, contains('7'));
    });

    test('groups do not leak into each other', () {
      final bins = symbolsInGroup(Mode.math, Group.bin);
      final textords = symbolsInGroup(Mode.math, Group.textord);
      expect(bins, isNot(contains('7')));
      expect(textords, isNot(contains('+')));
      expect(bins.intersection(textords), isEmpty);
    });

    test('every member resolves back to the same group', () {
      for (final group in Group.values) {
        for (final symbol in symbolsInGroup(Mode.math, group)) {
          expect(symbolGroup(Mode.math, symbol), group, reason: symbol);
        }
      }
    });

    test('the returned set is unmodifiable', () {
      final bins = symbolsInGroup(Mode.math, Group.bin);
      expect(() => bins.add('not-a-symbol'), throwsUnsupportedError);
    });
  });
}
