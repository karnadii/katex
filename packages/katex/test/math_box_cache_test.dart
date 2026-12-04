import 'package:flutter_test/flutter_test.dart';
import 'package:katex/katex.dart';
import 'package:katex_dart/katex_dart.dart';

void main() {
  group('MathBoxCache', () {
    test('returns the same tree for a repeated resolve', () {
      final cache = MathBoxCache();
      final first = cache.resolve('a+b', const KatexOptions());
      expect(
        identical(first, cache.resolve('a+b', const KatexOptions())),
        true,
      );
      expect(cache.length, 1);
    });

    test('evicts the least recently used entry when full', () {
      final cache = MathBoxCache(maxEntries: 2);
      const options = KatexOptions();
      final a = cache.resolve('a', options);
      cache.resolve('b', options);
      cache.resolve('a', options); // refresh 'a'
      cache.resolve('c', options);
      expect(cache.length, 2);
      expect(identical(cache.resolve('a', options), a), isTrue);
    });

    test('keys on the whole options, not only the display mode', () {
      final cache = MathBoxCache();
      final plain = cache.resolve('a+b', const KatexOptions());
      final leqno = cache.resolve('a+b', const KatexOptions(leqno: true));
      final wrapped = cache.resolve(
        'a+b+c+d=e+f+g+h',
        const KatexOptions(maxWidth: 4),
      );
      expect(identical(plain, leqno), isFalse);
      expect(cache.length, 3);
      expect(wrapped.height + wrapped.depth, greaterThan(plain.height));
    });

    test('failures are not cached', () {
      final cache = MathBoxCache();
      expect(
        () => cache.resolve(r'\frac{a}{', const KatexOptions()),
        throwsA(isA<ParseError>()),
      );
      expect(cache.length, 0);
    });

    test('clear drops every entry', () {
      final cache = MathBoxCache()..resolve('a', const KatexOptions());
      cache.clear();
      expect(cache.length, 0);
    });
  });
}
