/// A bounded cache of laid-out formulas.
library;

import 'package:flutter/foundation.dart';
import 'package:katex_widgets/src/render/text_run_painter.dart';
import 'package:katex_layout/katex_layout.dart';

/// A cache of laid-out formulas that drops the least recently used one.
///
/// Parsing a formula and laying it out is the expensive part of showing it;
/// painting is cheap. The widgets use [MathBoxCache.shared] unless you give them
/// a cache of your own, for example one that lives as long as a document.
///
/// An entry is found by the formula and everything that affects its layout.
/// Colour and font size do not, so changing them costs no new layout.
final class MathBoxCache {
  /// Creates a cache holding at most [maxEntries] formulas.
  MathBoxCache({this.maxEntries = 64})
    : assert(maxEntries > 0, 'maxEntries must be positive');

  /// The cache of every widget that is given none.
  static final MathBoxCache shared = MathBoxCache();

  /// The most formulas this cache keeps.
  final int maxEntries;

  // A LinkedHashMap, so the first key is always the least recently used.
  final Map<_Key, _Entry> _entries = <_Key, _Entry>{};

  /// The number of formulas in the cache.
  int get length => _entries.length;

  /// The layout of [tex] under [options], built if it is not in the cache.
  ///
  /// Invalid input is treated as in `renderToBox`: with
  /// [KatexOptions.throwOnError], which is the default, it throws a
  /// [KatexParseException], and without it the result shows the source in red.
  ///
  /// Text in scripts the KaTeX fonts lack is measured with the fonts Flutter
  /// paints it in, [fontFamilyFallback] first. Set
  /// [KatexOptions.measureTextRun] to measure it yourself.
  ///
  /// Treat returned trees as immutable. Call [clear] if the decisions of
  /// a trust callback or the behavior of a custom measurer change.
  ///
  /// To fill the cache before a widget is built, pass what the widget will use:
  ///
  /// ```dart
  /// cache.resolve(
  ///   r'\frac{a}{b}',
  ///   options: const KatexOptions(throwOnError: false),
  /// );
  /// ```
  BoxNode resolve(
    String tex, {
    KatexOptions options = const KatexOptions(),
    List<String> fontFamilyFallback = const <String>[],
  }) => _lookUp(tex, options, fontFamilyFallback).box;

  /// Drops every formula.
  void clear() => _entries.clear();

  _Entry _lookUp(
    String tex,
    KatexOptions options,
    List<String> fontFamilyFallback,
  ) {
    final key = _Key(tex, options, fontFamilyFallback, fontChanges);
    final hit = _entries.remove(key);
    if (hit != null) return _entries[key.snapshot()] = hit;
    final entry = _build(
      tex,
      identical(options.measureTextRun, defaultTextRunMeasurer)
          ? options.copyWith(
              measureTextRun: flutterTextRunMeasurer(
                fontFamilyFallback: fontFamilyFallback,
              ),
            )
          : options,
    );
    _entries[key.snapshot()] = entry;
    if (_entries.length > maxEntries) _entries.remove(_entries.keys.first);
    return entry;
  }

  static _Entry _build(String tex, KatexOptions options) {
    try {
      final nodes = parseToNodes(tex, options: options);
      return (box: renderNodesToBox(nodes, options: options), error: null);
    } on KatexParseException catch (error) {
      if (options.throwOnError) rethrow;
      return (box: renderToBox(tex, options: options), error: error);
    }
  }
}

/// What the widgets need from [MathBoxCache] beyond its API. Not exported.
extension MathBoxCacheInternals on MathBoxCache {
  /// [MathBoxCache.resolve], but throws the [KatexParseException] of a [tex] that cannot
  /// be parsed whatever the [options] say, for a caller that shows it itself.
  BoxNode resolveOrThrow(
    String tex, {
    required KatexOptions options,
    required List<String> fontFamilyFallback,
  }) {
    final entry = _lookUp(tex, options, fontFamilyFallback);
    if (entry.error case final error?) throw error;
    return entry.box;
  }
}

/// A layout, and the reason if it only shows the source of a formula.
typedef _Entry = ({BoxNode box, KatexParseException? error});

@immutable
class _Key {
  const _Key(this.tex, this.options, this.fontFamilies, this.fontChanges);

  final String tex;
  final KatexOptions options;
  final List<String> fontFamilies;
  final int fontChanges;

  /// A copy that does not change if the caller changes its map or list.
  _Key snapshot() {
    final macros = options.macros;
    return _Key(
      tex,
      macros == null ? options : options.copyWith(macros: Map.of(macros)),
      List.of(fontFamilies),
      fontChanges,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _Key &&
      tex == other.tex &&
      options == other.options &&
      fontChanges == other.fontChanges &&
      listEquals(fontFamilies, other.fontFamilies);

  @override
  int get hashCode =>
      Object.hash(tex, options, Object.hashAll(fontFamilies), fontChanges);
}
