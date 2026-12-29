import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:katex_widgets/src/math_box_cache.dart';
import 'package:katex_widgets/src/math_error.dart';
import 'package:katex_widgets/src/math_view.dart';
import 'package:katex_widgets/src/render/box_painter.dart';
import 'package:katex_layout/katex_layout.dart';

/// Shows a LaTeX formula piece by piece.
///
/// ```dart
/// AnimatedMath(r'\int_0^1 x^2 \, dx')
/// AnimatedMath(r'E = mc^2', mode: MathAnimationMode.fadeIn)
/// AnimatedMath(r'a + b = c', stepDuration: Duration(milliseconds: 300))
/// ```
///
/// It plays when it is first built, and again when [tex] or [mode] changes.
/// Give it a [controller] to play, reverse or loop it yourself.
///
/// All other parameters are those of `Math`.
class AnimatedMath extends StatefulWidget {
  /// Shows the formula [tex] piece by piece.
  const AnimatedMath(
    this.tex, {
    super.key,
    this.mode = MathAnimationMode.leftToRight,
    this.duration = const Duration(milliseconds: 700),
    this.stepDuration,
    this.curve = Curves.easeOutCubic,
    this.autoPlay = true,
    this.controller,
    this.onCompleted,
    this.displayMode = false,
    this.fontSize,
    this.color,
    this.options,
    this.softWrap = false,
    this.maxWidth,
    this.minShrinkScale,
    this.haloColor,
    this.haloWidth = 3,
    this.textScaler,
    this.throwOnError = false,
    this.onError,
    this.cache,
  }) : assert(
         minShrinkScale == null || (minShrinkScale > 0 && minShrinkScale <= 1),
         'minShrinkScale must be in (0, 1]',
       );

  /// How the formula appears.
  final MathAnimationMode mode;

  /// How long the whole animation takes. Not used with [stepDuration] or a
  /// [controller].
  final Duration duration;

  /// How long each letter or line takes, for a steady pace whatever the length
  /// of the formula.
  ///
  /// Replaces [duration] and [curve]. Not used with a [controller].
  final Duration? stepDuration;

  /// The easing of the whole animation. Not used with [stepDuration].
  final Curve curve;

  /// Whether to play when the widget is first built and when [tex] or [mode]
  /// changes. When false the formula is shown in full. An external
  /// [controller] always controls the reveal.
  final bool autoPlay;

  /// Plays the animation from 0 to 1, instead of the widget itself.
  ///
  /// You dispose it. A widget cannot change between having a controller and
  /// having none; give it another key.
  final AnimationController? controller;

  /// Called each time the animation completes.
  final VoidCallback? onCompleted;

  /// The LaTeX source, for example `r'\frac{a}{b}'`.
  final String tex;

  /// Whether to typeset as display math, on a line of its own, instead of as
  /// inline math.
  final bool displayMode;

  /// The size of the formula in logical pixels per em, before [textScaler].
  ///
  /// Defaults to the font size of the surrounding [DefaultTextStyle].
  final double? fontSize;

  /// The colour of everything the formula gives no colour of its own.
  ///
  /// Defaults to the colour of the surrounding [DefaultTextStyle].
  final Color? color;

  /// Your macros, [KatexOptions.trust] and the other options of KaTeX.
  ///
  /// Its `displayMode`, `fontSize`, `throwOnError` and `maxWidth` are not used:
  /// the widget has its own.
  final KatexOptions? options;

  /// Whether to wrap a formula that is wider than the widget may be.
  ///
  /// It is broken after a top-level operator (`+`, `\times`), after a top-level
  /// relation (`=`, `<`) or at `\allowbreak`, and nowhere else: a wide fraction
  /// overflows. Has no effect where the width is unbounded, as in a [Row].
  final bool softWrap;

  /// The width in logical pixels to wrap at, instead of the one the parent
  /// allows. Wraps also without [softWrap].
  final double? maxWidth;

  /// How far a formula that is still too wide after wrapping may shrink, as a
  /// fraction of its size. `null` never shrinks it.
  ///
  /// If it would have to be smaller than this, it keeps its size and overflows,
  /// so you can let the user scroll. Needs a width to fit: [maxWidth], or
  /// [softWrap] where the width is bounded.
  final double? minShrinkScale;

  /// The colour of an outline behind the formula, which keeps it readable on
  /// top of a picture or a curve. `null` draws none.
  final Color? haloColor;

  /// The width of the outline in logical pixels.
  final double haloWidth;

  /// How the text size setting of the user changes [fontSize].
  ///
  /// Defaults to that of the surrounding [MediaQuery], as for [Text].
  final TextScaler? textScaler;

  /// Whether to throw while building if [tex] is not valid.
  ///
  /// Without it, source that cannot be parsed is shown by [onError], and an
  /// unknown command is red among the rest of the formula.
  final bool throwOnError;

  /// Builds what to show instead of source that cannot be parsed.
  ///
  /// Defaults to the source itself, in red.
  final MathErrorBuilder? onError;

  /// Where the layout is kept. Defaults to [MathBoxCache.shared].
  final MathBoxCache? cache;

  @override
  State<AnimatedMath> createState() => _AnimatedMathState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('tex', tex))
      ..add(DiagnosticsProperty<MathAnimationMode>('mode', mode));
  }
}

class _AnimatedMathState extends State<AnimatedMath>
    with SingleTickerProviderStateMixin {
  /// The controller of this widget, unless it was given one.
  AnimationController? _own;
  late CurvedAnimation _progress;
  bool _hasStarted = false;

  AnimationController get _controller => widget.controller ?? _own!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) _own = AnimationController(vsync: this);
    _listen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The number of pieces depends on the context, so not in initState.
    if (_hasStarted) return;
    _hasStarted = true;
    _own?.duration = _duration;
    if (widget.autoPlay) _own?.forward(from: 0);
  }

  @override
  void didUpdateWidget(AnimatedMath oldWidget) {
    super.didUpdateWidget(oldWidget);
    assert(
      (oldWidget.controller == null) == (widget.controller == null),
      'AnimatedMath cannot change between having a controller and having none. '
      'Give it another key.',
    );
    final oldController = oldWidget.controller ?? _own!;
    if (oldController != _controller || _curveOf(oldWidget) != _curve) {
      oldController.removeStatusListener(_handleStatus);
      _progress.dispose();
      _listen();
    }
    if (!widget.autoPlay && oldWidget.autoPlay) _own?.stop();
    _own?.duration = _duration;
    final isOther =
        oldWidget.tex != widget.tex || oldWidget.mode != widget.mode;
    if (widget.autoPlay && (isOther || !oldWidget.autoPlay)) {
      _own?.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleStatus);
    _progress.dispose();
    _own?.dispose();
    super.dispose();
  }

  void _listen() {
    _progress = CurvedAnimation(parent: _controller, curve: _curve);
    _controller.addStatusListener(_handleStatus);
  }

  void _handleStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    final callback = widget.onCompleted;
    if (callback == null) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.isCompleted) callback();
      });
    } else {
      callback();
    }
  }

  Curve get _curve => _curveOf(widget);

  /// Every piece takes the same time under a `stepDuration`.
  static Curve _curveOf(AnimatedMath widget) =>
      widget.controller != null || widget.stepDuration == null
      ? widget.curve
      : Curves.linear;

  Duration get _duration {
    final step = widget.stepDuration;
    return step == null ? widget.duration : step * _countPieces();
  }

  /// How many pieces of the formula appear one after another.
  int _countPieces() {
    if (widget.mode == MathAnimationMode.fadeIn) return 1;
    try {
      final box = MathSource.of(
        context,
        widget.tex,
        displayMode: widget.displayMode,
        throwOnError: widget.throwOnError,
        options: widget.options,
        cache: widget.cache,
      ).layOut();
      final count = countRevealableLeaves(box);
      return count < 1 ? 1 : count;
    } on Object {
      // The build shows the error or throws it.
      return 1;
    }
  }

  @override
  Widget build(BuildContext context) => MathView(
    widget.tex,
    displayMode: widget.displayMode,
    fontSize: widget.fontSize,
    color: widget.color,
    options: widget.options,
    softWrap: widget.softWrap,
    maxWidth: widget.maxWidth,
    minShrinkScale: widget.minShrinkScale,
    haloColor: widget.haloColor,
    haloWidth: widget.haloWidth,
    textScaler: widget.textScaler,
    throwOnError: widget.throwOnError,
    onError: widget.onError,
    cache: widget.cache,
    animationMode: _own != null && !widget.autoPlay
        ? MathAnimationMode.none
        : widget.mode,
    progress: _progress,
  );
}
