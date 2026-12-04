import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katex/katex.dart';
import 'package:katex_dart/katex_dart.dart';

void main() {
  mathApiCleanupTests();
  testWidgets('renders valid inline TeX without error', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Math(r'\frac{a}{b}')));

    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('renders valid TeX in display mode', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Math(r'\frac{a}{b}', displayMode: true)),
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsOneWidget);
  });

  testWidgets('rendered CustomPaint has non-zero size', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: Math(r'\frac{a}{b}'))),
    );

    final size = tester.getSize(find.byType(Math));
    expect(size.width, greaterThan(0));
    expect(size.height, greaterThan(0));
  });

  testWidgets('honors explicit fontSize for sizing', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: Math(r'\frac{a}{b}', fontSize: 40)),
      ),
    );

    final big = tester.getSize(find.byType(Math));

    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: Math(r'\frac{a}{b}', fontSize: 20)),
      ),
    );

    final small = tester.getSize(find.byType(Math));
    expect(big.width, greaterThan(small.width));
    expect(big.height, greaterThan(small.height));
  });

  testWidgets('invokes onError builder for invalid TeX when not throwing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Math(
          r'\frac{a}{',
          onError: (context, error) => const Text('error-fallback'),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('error-fallback'), findsOneWidget);
  });

  testWidgets('shows default fallback for invalid TeX without onError', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Math(r'\frac{a}{')));

    expect(tester.takeException(), isNull);
    // Default fallback renders the raw source.
    expect(find.text(r'\frac{a}{'), findsOneWidget);
  });

  testWidgets('rethrows for invalid TeX when throwOnError is true', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Math(r'\frac{a}{', throwOnError: true)),
    );

    expect(tester.takeException(), isA<ParseError>());
  });
}

void mathApiCleanupTests() {
  group('Math shared options', () {
    testWidgets('recolouring reuses the cached layout', (tester) async {
      final cache = MathBoxCache();
      Future<void> pump(Color color) => tester.pumpWidget(
        MaterialApp(
          home: Math('a+b', color: color, cache: cache),
        ),
      );
      await pump(const Color(0xFFFF0000));
      await pump(const Color(0xFF0000FF));
      expect(cache.length, 1);
    });

    testWidgets('paints a halo without throwing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Math(r'\sqrt{x}', haloColor: Color(0xFFFFFFFF)),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('shrinks to the budget but never below minShrinkScale', (
      tester,
    ) async {
      const tex = r'\frac{aaaaaaaa}{b}';
      Future<Size> sizeFor({double? floor}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Align(
              alignment: Alignment.topLeft,
              child: Math(
                tex,
                fontSize: 20,
                maxWidth: 40,
                minShrinkScale: floor,
              ),
            ),
          ),
        );
        return tester.getSize(
          find
              .descendant(
                of: find.byType(Math),
                matching: find.byType(Semantics),
              )
              .first,
        );
      }

      final natural = await sizeFor();
      final shrunk = await sizeFor(floor: 0.1);
      final floored = await sizeFor(floor: 0.99);
      expect(shrunk.width, lessThan(natural.width));
      expect(floored.width, natural.width);
    });
  });
}
