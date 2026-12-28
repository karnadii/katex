import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_katex/flutter_katex.dart';
import 'package:katex_layout/katex_layout.dart';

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
      final b = cache.resolve('b', options);
      cache.resolve('a', options); // refresh 'a'
      cache.resolve('c', options); // evicts 'b'
      expect(cache.length, 2);
      expect(identical(cache.resolve('a', options), a), isTrue);
      expect(identical(cache.resolve('b', options), b), isFalse);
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

    test('throwing failures are not cached', () {
      final cache = MathBoxCache();
      expect(
        () => cache.resolve(r'\frac{a}{', const KatexOptions()),
        throwsA(isA<ParseError>()),
      );
      expect(cache.length, 0);
    });

    test('a cache warmed with the defaults is hit by the defaults', () {
      final cache = MathBoxCache();
      final warmed = cache.resolve('x^2', flutterKatexOptions());
      expect(
        identical(cache.resolve('x^2', flutterKatexOptions()), warmed),
        true,
      );
      expect(cache.length, 1);
    });

    test('mutating a macros map afterwards cannot serve a stale tree', () {
      final cache = MathBoxCache();
      final macros = <String, Object?>{r'\R': 'a'};
      final first = cache.resolve(r'\R', KatexOptions(macros: macros));
      macros[r'\R'] = 'abc';
      final second = cache.resolve(r'\R', KatexOptions(macros: macros));
      expect(identical(first, second), isFalse);
      expect(second.width, greaterThan(first.width));
    });

    test('changing the text-run font families misses the cache', () {
      final cache = MathBoxCache();
      final before = katexTextRunFontFamilies;
      addTearDown(() => katexTextRunFontFamilies = before);
      final first = cache.resolve('x', const KatexOptions());
      katexTextRunFontFamilies = ['Some Font'];
      final second = cache.resolve('x', const KatexOptions());
      expect(identical(first, second), isFalse);
    });

    test('clear drops every entry', () {
      final cache = MathBoxCache()..resolve('a', const KatexOptions());
      cache.clear();
      expect(cache.length, 0);
    });
  });
}
