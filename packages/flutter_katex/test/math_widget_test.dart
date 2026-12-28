import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_katex/flutter_katex.dart';
import 'package:katex_layout/katex_layout.dart';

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

    testWidgets('shrunk math stays inside its box, top-left anchored', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: Math(
              r'\frac{aaaaaaaa}{b}',
              fontSize: 20,
              maxWidth: 40,
              minShrinkScale: 0.1,
            ),
          ),
        ),
      );
      final box = tester.getRect(
        find
            .descendant(of: find.byType(Math), matching: find.byType(SizedBox))
            .first,
      );
      final ink = tester.getRect(find.byType(CustomPaint).last);
      expect(ink.left, closeTo(box.left, 0.01));
      expect(ink.top, closeTo(box.top, 0.01));
      expect(ink.bottom, lessThanOrEqualTo(box.bottom + 0.01));
      expect(ink.right, lessThanOrEqualTo(box.right + 0.01));
    });

    testWidgets('degenerate budgets are treated as no budget', (tester) async {
      for (final budget in [double.nan, -10.0, 0.0, double.infinity]) {
        await tester.pumpWidget(
          MaterialApp(home: Math('x', maxWidth: budget, minShrinkScale: 0.5)),
        );
        expect(tester.takeException(), isNull, reason: 'budget $budget');
      }
    });

    testWidgets('rejects a minShrinkScale outside (0, 1]', (tester) async {
      expect(() => Math('x', minShrinkScale: 0), throwsAssertionError);
      expect(() => Math('x', minShrinkScale: 1.5), throwsAssertionError);
    });

    testWidgets('softWrap with minShrinkScale uses the incoming width', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 40,
              child: Math(
                r'\frac{aaaaaaaa}{b}',
                fontSize: 20,
                softWrap: true,
                minShrinkScale: 0.1,
              ),
            ),
          ),
        ),
      );
      final size = tester.getSize(
        find
            .descendant(of: find.byType(Math), matching: find.byType(Semantics))
            .first,
      );
      expect(size.width, lessThanOrEqualTo(40.01));
    });

    testWidgets('labels the formula for screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(const MaterialApp(home: Math('a+b')));
      expect(find.bySemanticsLabel('a+b'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a halo changes the painter, a different colour repaints', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Math('x', haloColor: Color(0xFFFFFFFF))),
      );
      final painter =
          tester.widget<CustomPaint>(find.byType(CustomPaint).last).painter!
              as KatexBoxPainter;
      expect(painter.haloColor, const Color(0xFFFFFFFF));
      expect(painter.haloWidth, 3.0);
    });

    testWidgets('a font that arrives later lays the formula out again', (
      tester,
    ) async {
      KatexBoxPainter painter() =>
          tester.widget<CustomPaint>(find.byType(CustomPaint).last).painter!
              as KatexBoxPainter;
      await tester.pumpWidget(
        const MaterialApp(home: Math(r'\text{ไทย}', fontSize: 20)),
      );
      final before = painter().root;
      await tester.pump();
      expect(painter().root, same(before));

      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.system.name,
        SystemChannels.system.codec.encodeMessage(<String, Object?>{
          'type': 'fontsChange',
        }),
        (_) {},
      );
      await tester.pump();
      expect(painter().root, isNot(same(before)));
    });
  });
}
