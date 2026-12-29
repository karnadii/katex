import 'package:flutter_test/flutter_test.dart';
import 'package:katex_widgets/katex_widgets.dart';
import 'package:katex_layout/katex_layout.dart';

void main() {
  group('MathBoxCache', () {
    test('returns the same tree for a repeated resolve', () {
      final cache = MathBoxCache();
      final first = cache.resolve('a+b', options: const KatexOptions());
      expect(
        identical(first, cache.resolve('a+b', options: const KatexOptions())),
        true,
      );
      expect(cache.length, 1);
    });

    test('evicts the least recently used entry when full', () {
      final cache = MathBoxCache(maxEntries: 2);
      const options = KatexOptions();
      final a = cache.resolve('a', options: options);
      final b = cache.resolve('b', options: options);
      cache.resolve('a', options: options); // refresh 'a'
      cache.resolve('c', options: options); // evicts 'b'
      expect(cache.length, 2);
      expect(identical(cache.resolve('a', options: options), a), isTrue);
      expect(identical(cache.resolve('b', options: options), b), isFalse);
    });

    test('keys on the whole options, not only the display mode', () {
      final cache = MathBoxCache();
      final plain = cache.resolve('a+b', options: const KatexOptions());
      final leqno = cache.resolve(
        'a+b',
        options: const KatexOptions(leqno: true),
      );
      final wrapped = cache.resolve(
        'a+b+c+d=e+f+g+h',
        options: const KatexOptions(maxWidth: 4),
      );
      expect(identical(plain, leqno), isFalse);
      expect(cache.length, 3);
      expect(wrapped.height + wrapped.depth, greaterThan(plain.height));
    });

    test('throwing failures are not cached', () {
      final cache = MathBoxCache();
      expect(
        () => cache.resolve(r'\frac{a}{', options: const KatexOptions()),
        throwsA(isA<KatexParseException>()),
      );
      expect(cache.length, 0);
    });

    test('cache hits retain independent keys after caller mutation', () {
      final cache = MathBoxCache(maxEntries: 1);
      final macros = {'a': 'b'};
      final fonts = ['First'];
      final options = KatexOptions(macros: macros);
      for (var i = 0; i < 2; i++) {
        cache.resolve('x', options: options, fontFamilyFallback: fonts);
      }
      macros.clear();
      fonts.clear();
      cache.resolve('y');
      expect(cache.length, 1);
    });

    test('mutating a macros map afterwards cannot serve a stale tree', () {
      final cache = MathBoxCache();
      final macros = <String, String>{r'\R': 'a'};
      final first = cache.resolve(r'\R', options: KatexOptions(macros: macros));
      macros[r'\R'] = 'abc';
      final second = cache.resolve(
        r'\R',
        options: KatexOptions(macros: macros),
      );
      expect(identical(first, second), isFalse);
      expect(second.width, greaterThan(first.width));
    });

    test('without throwOnError the red source is kept, with it nothing', () {
      final cache = MathBoxCache();
      const lenient = KatexOptions(throwOnError: false);
      final box = cache.resolve(r'\frac{a}{', options: lenient);
      expect(cache.resolve(r'\frac{a}{', options: lenient), same(box));
      expect(
        () => cache.resolve(r'\frac{a}{'),
        throwsA(isA<KatexParseException>()),
      );
      expect(cache.length, 1);
    });

    test('other fallback fonts are another layout', () {
      final cache = MathBoxCache();
      final first = cache.resolve('x');
      final second = cache.resolve('x', fontFamilyFallback: ['Some Font']);
      expect(second, isNot(same(first)));
      expect(
        cache.resolve('x', fontFamilyFallback: ['Some Font']),
        same(second),
      );
    });

    test('text is measured with the fonts Flutter has', () {
      const tex = r'\text{ไทยไทยไทย}';
      final box = MathBoxCache().resolve(tex);
      final measured = renderToBox(
        tex,
        options: KatexOptions(measureTextRun: flutterTextRunMeasurer()),
      );
      expect(box.width, measured.width);
    });

    test('a measurer of the caller is used', () {
      final box = MathBoxCache().resolve(
        r'\text{ไทย}',
        options: KatexOptions(
          measureTextRun: (_) =>
              const TextRunMetrics(width: 42, height: 1, depth: 0),
        ),
      );
      expect(box.width, 42);
    });

    test('clear drops every entry', () {
      final cache = MathBoxCache()..resolve('a', options: const KatexOptions());
      cache.clear();
      expect(cache.length, 0);
    });
  });
}
