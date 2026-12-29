/// What `Math`, `AnimatedMath` and `mathSpan` have in common.
library;

import 'package:flutter/material.dart';
import 'package:katex_layout/katex_layout.dart' show defaultTextRunMeasurer;
import 'package:katex_widgets/katex_widgets.dart';
import 'package:katex_widgets/src/render/render_math.dart';
import 'package:flutter_test/flutter_test.dart';

const _long = 'a + b + c + d + e + f + g + h = i + j + k + l + m + n';
const _style = TextStyle(fontSize: 20, color: Color(0xFF112233));

/// One of the three ways to show a formula.
typedef _Show = Widget Function(
  String tex, {
  double? fontSize,
  Color? color,
  KatexOptions? options,
  double? maxWidth,
  double? minShrinkScale,
  Color? haloColor,
  bool throwOnError,
  MathErrorBuilder? onError,
  MathBoxCache? cache,
});

final Map<String, _Show> _ways = {
  'Math': Math.new,
  'AnimatedMath': AnimatedMath.new,
  'mathSpan':
      (
        tex, {
        fontSize,
        color,
        options,
        maxWidth,
        minShrinkScale,
        haloColor,
        throwOnError = false,
        onError,
        cache,
      }) => Text.rich(
        mathSpan(
          tex,
          fontSize: fontSize,
          color: color,
          options: options,
          maxWidth: maxWidth,
          minShrinkScale: minShrinkScale,
          haloColor: haloColor,
          throwOnError: throwOnError,
          onError: onError,
          cache: cache,
        ),
      ),
};

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  TextStyle style = _style,
  TextScaler textScaler = TextScaler.noScaling,
}) => tester.pumpWidget(
  Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(textScaler: textScaler),
      child: DefaultTextStyle(
        style: style,
        child: Align(alignment: Alignment.topLeft, child: child),
      ),
    ),
  ),
);

RenderMath _math(WidgetTester tester) =>
    tester.renderObject<RenderMath>(find.byType(MathLeaf));

/// The size on the screen, which includes the scale of a paragraph.
Size _shown(WidgetTester tester) => tester.getRect(find.byType(MathLeaf)).size;

void main() {
  testWidgets('a wrapped measurement error reaches onError', (tester) async {
    var calls = 0;
    final options = KatexOptions(
      measureTextRun: (request) {
        if (++calls > 1) throw StateError('measurement failed');
        return defaultTextRunMeasurer(request);
      },
    );
    await _pump(
      tester,
      Math(
        r'\text{مرحبا}+a+b+c+d',
        options: options,
        maxWidth: 25,
        cache: MathBoxCache(),
        onError: (_, details) => const Text('measurement fallback'),
      ),
    );
    await tester.pump();
    expect(find.text('measurement fallback'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final MapEntry(key: name, value: show) in _ways.entries) {
    group(name, () {
      testWidgets('takes size and colour from the text around it', (
        tester,
      ) async {
        await _pump(tester, show('x'));
        expect(_math(tester).painter.fontSize, 20);
        expect(_math(tester).painter.color, const Color(0xFF112233));

        await _pump(
          tester,
          show('x', fontSize: 30, color: const Color(0xFF00FF00)),
        );
        expect(_math(tester).painter.fontSize, 30);
        expect(_math(tester).painter.color, const Color(0xFF00FF00));
      });

      testWidgets('has a size without any style', (tester) async {
        await _pump(tester, show('x'), style: const TextStyle());
        expect(_math(tester).painter.fontSize, 14);
      });

      testWidgets('follows the text size of the user, once', (tester) async {
        await _pump(tester, show('x'));
        final before = _shown(tester);
        await _pump(tester, show('x'), textScaler: const TextScaler.linear(2));
        expect(_shown(tester).width, closeTo(before.width * 2, 0.01));
        expect(_shown(tester).height, closeTo(before.height * 2, 0.01));
      });

      testWidgets('takes macros and trust', (tester) async {
        await _pump(
          tester,
          show(
            r'\two{x}\href{https://example.com}{y}',
            options: const KatexOptions(
              macros: {r'\two': '#1#1'},
              trust: KatexTrust.all,
            ),
          ),
        );
        final withMacro = _shown(tester).width;
        await _pump(tester, show('xxy'));
        expect(withMacro, closeTo(_shown(tester).width, 0.01));
      });

      testWidgets('uses the fallback fonts of the text around it', (
        tester,
      ) async {
        await _pump(
          tester,
          show(r'\text{ไทย}'),
          style: _style.copyWith(fontFamilyFallback: ['Noto Sans Thai']),
        );
        expect(_math(tester).painter.fontFamilyFallback, ['Noto Sans Thai']);
      });

      testWidgets('wraps at maxWidth', (tester) async {
        await _pump(tester, show(_long));
        final natural = _shown(tester);
        await _pump(tester, show(_long, maxWidth: 200));
        expect(_shown(tester).width, lessThanOrEqualTo(200));
        expect(_shown(tester).height, greaterThan(natural.height));
      });

      testWidgets('shrinks to maxWidth', (tester) async {
        await _pump(
          tester,
          show(r'\frac{aaaaaaaa}{b}', maxWidth: 40, minShrinkScale: 0.1),
        );
        expect(_shown(tester).width, closeTo(40, 0.01));
      });

      testWidgets('paints a halo', (tester) async {
        await _pump(tester, show('x', haloColor: const Color(0xFFFFFFFF)));
        expect(_math(tester).painter.haloColor, const Color(0xFFFFFFFF));
        expect(tester.takeException(), isNull);
      });

      testWidgets('keeps the layout in the cache it is given', (tester) async {
        final cache = MathBoxCache();
        await _pump(tester, show('x', cache: cache));
        await _pump(tester, show('x', color: Colors.red, cache: cache));
        await _pump(tester, show('x', fontSize: 9, cache: cache));
        expect(cache.length, 1);
      });

      testWidgets('shows invalid source in red', (tester) async {
        await _pump(tester, show(r'\frac{a}{'));
        final text = tester.widget<Text>(find.text(r'\frac{a}{'));
        expect(text.style!.color, const Color(0xFFCC0000));
      });

      testWidgets('gives invalid source to onError', (tester) async {
        MathErrorDetails? seen;
        await _pump(
          tester,
          show(
            r'\frac{a}{',
            onError: (context, details) {
              seen = details;
              return const Text('no');
            },
          ),
        );
        expect(find.text('no'), findsOneWidget);
        expect(seen!.tex, r'\frac{a}{');
        expect(seen!.error, isA<KatexParseException>());
      });

      testWidgets('scales what onError shows once', (tester) async {
        Widget error(BuildContext context, MathErrorDetails details) =>
            const Text('no');
        Size size() => tester.getRect(find.text('no')).size;
        await _pump(tester, show(r'\frac', onError: error));
        final before = size();
        await _pump(
          tester,
          show(r'\frac', onError: error),
          textScaler: const TextScaler.linear(2),
        );
        expect(size().width, closeTo(before.width * 2, 1));
      });

      testWidgets('shows an unknown command within the formula', (
        tester,
      ) async {
        var errors = 0;
        await _pump(
          tester,
          show(
            r'x + \nope',
            onError: (context, details) {
              errors++;
              return const SizedBox();
            },
          ),
        );
        expect(find.byType(MathLeaf), findsOneWidget);
        expect(errors, 0);
      });

      testWidgets('throws with throwOnError', (tester) async {
        for (final tex in [r'\frac{a}{', r'x + \nope']) {
          await _pump(tester, const SizedBox());
          await _pump(tester, show(tex, throwOnError: true));
          expect(
            tester.takeException(),
            isA<KatexParseException>(),
            reason: tex,
          );
        }
      });

      testWidgets('has an intrinsic size', (tester) async {
        await _pump(tester, IntrinsicWidth(child: show(_long, maxWidth: 200)));
        expect(tester.takeException(), isNull);
        await _pump(tester, IntrinsicHeight(child: show(_long)));
        expect(tester.takeException(), isNull);
      });

      testWidgets('is read as its source', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, show('a+b'));
        expect(find.bySemanticsLabel('a+b'), findsOneWidget);
        handle.dispose();
      });

      testWidgets('sits on the baseline of the text in a row', (tester) async {
        await _pump(
          tester,
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('text', style: TextStyle(fontSize: 40)),
              show(r'\frac{a}{b}'),
            ],
          ),
        );
        double baseline(Finder finder) {
          final box = tester.renderObject<RenderBox>(finder);
          return box.localToGlobal(Offset.zero).dy +
              box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!;
        }

        // The text engine rounds the height of a line, hence the tolerance.
        final math = _math(tester);
        final ink =
            (math.painter.root.height + math.painter.inkPadEm) *
            math.painter.fontSize;
        expect(
          math.localToGlobal(Offset.zero).dy + ink,
          closeTo(baseline(find.text('text')), 0.5),
        );
      });
    });
  }

  group('softWrap', () {
    testWidgets('has the intrinsic widths of a wrapping text', (tester) async {
      await _pump(tester, const Math(_long, softWrap: true));
      final math = _math(tester);
      final natural = math.getMaxIntrinsicWidth(double.infinity);
      final narrowest = math.getMinIntrinsicWidth(double.infinity);
      expect(natural, closeTo(math.size.width, 0.01));
      expect(narrowest, lessThan(60));
      expect(
        math.getMinIntrinsicHeight(100),
        greaterThan(math.getMinIntrinsicHeight(natural)),
      );
      // At its narrowest it still fits.
      expect(
        math.getDryLayout(BoxConstraints(maxWidth: narrowest)).width,
        lessThanOrEqualTo(narrowest + 0.01),
      );
    });

    testWidgets('stays on one line at its widest', (tester) async {
      await _pump(
        tester,
        const IntrinsicWidth(child: Math(_long, softWrap: true)),
      );
      expect(tester.takeException(), isNull);
      final one = tester.getSize(find.byType(Math)).height;
      await _pump(tester, const Math(_long));
      expect(one, closeTo(tester.getSize(find.byType(Math)).height, 0.01));
    });

    testWidgets('works in a table with intrinsic columns', (tester) async {
      await _pump(
        tester,
        Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          children: const [
            TableRow(children: [Text('a'), Math(_long, softWrap: true)]),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('wraps again when its parent changes', (tester) async {
      for (final width in [400.0, 150.0, 400.0]) {
        await _pump(
          tester,
          SizedBox(width: width, child: const Math(_long, softWrap: true)),
        );
        expect(_math(tester).painter.size.width, lessThanOrEqualTo(width));
      }
    });
  });

  testWidgets('a dry layout and baseline are those of the real one', (
    tester,
  ) async {
    for (final math in const [
      Math(r'\frac{a}{b}'),
      Math(_long, softWrap: true, minShrinkScale: 0.5),
      Math(_long, maxWidth: 90),
    ]) {
      await _pump(tester, SizedBox(width: 120, child: Center(child: math)));
      final box = _math(tester);
      const constraints = BoxConstraints(maxWidth: 120, maxHeight: 600);
      expect(box.getDryLayout(constraints), box.size);
      expect(
        box.getDryBaseline(constraints, TextBaseline.alphabetic),
        closeTo(
          (box.painter.root.height + box.painter.inkPadEm) *
              box.painter.fontSize,
          0.01,
        ),
      );
    }
  });

  testWidgets('a formula in a paragraph is as close as letters are', (
    tester,
  ) async {
    await _pump(tester, Text.rich(mathSpan('x', fontSize: 100)));
    final root = _math(tester).painter.root;
    expect(_shown(tester).width, closeTo(root.width * 100, 0.01));
  });

  testWidgets('a tap anywhere on the formula hits it', (tester) async {
    var taps = 0;
    await _pump(
      tester,
      GestureDetector(
        onTap: () => taps++,
        child: const Math('x', fontSize: 80),
      ),
    );
    await tester.tapAt(const Offset(2, 2));
    expect(taps, 1);
  });

  group('AnimatedMath', () {
    const tex = 'a + b';
    late int completed;
    setUp(() => completed = 0);

    Widget build({
      String tex = tex,
      Color? color,
      double? fontSize,
      Duration? step,
      MathAnimationMode mode = MathAnimationMode.leftToRight,
      AnimationController? controller,
    }) => AnimatedMath(
      tex,
      color: color,
      fontSize: fontSize,
      stepDuration: step,
      mode: mode,
      controller: controller,
      onCompleted: () => completed++,
    );

    testWidgets('does not play again for a new look', (tester) async {
      await _pump(tester, build());
      await tester.pumpAndSettle();
      expect(completed, 1);
      await _pump(tester, build(color: Colors.red));
      await _pump(tester, build(color: Colors.red, fontSize: 40));
      expect(tester.hasRunningAnimations, isFalse);
      expect(_math(tester).painter.color, Colors.red);
      expect(completed, 1);
    });

    testWidgets('keeps playing through a new look', (tester) async {
      await _pump(tester, build());
      await tester.pump(const Duration(milliseconds: 350));
      final before = _math(tester).painter.progress!.value;
      await _pump(tester, build(color: Colors.red));
      expect(_math(tester).painter.progress!.value, before);
      await tester.pumpAndSettle();
      expect(completed, 1);
    });

    testWidgets('plays again for another formula or mode', (tester) async {
      await _pump(tester, build());
      await tester.pumpAndSettle();
      await _pump(tester, build(tex: 'c'));
      await tester.pumpAndSettle();
      expect(completed, 2);
      await _pump(tester, build(tex: 'c', mode: MathAnimationMode.fadeIn));
      await tester.pumpAndSettle();
      expect(completed, 3);
    });

    testWidgets('can be given another controller', (tester) async {
      AnimationController controller() {
        final controller = AnimationController(
          vsync: tester,
          duration: const Duration(milliseconds: 100),
        );
        addTearDown(controller.dispose);
        return controller;
      }

      final first = controller();
      final second = controller();
      await _pump(tester, build(controller: first));
      await _pump(tester, build(controller: second));
      second.value = 0.5;
      expect(_math(tester).painter.progress!.value, greaterThan(0));
      first.value = 1;
      expect(completed, 0);
      second.value = 1;
      expect(completed, 1);
    });

    testWidgets('repaints on each tick without a new layout', (tester) async {
      await _pump(tester, build());
      final painter = _math(tester).painter;
      await tester.pump(const Duration(milliseconds: 100));
      expect(_math(tester).debugNeedsPaint, isFalse);
      expect(_math(tester).painter, same(painter));
      await tester.pumpAndSettle();
    });
  });
}
