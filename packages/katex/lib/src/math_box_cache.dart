/// A bounded cache of laid-out box trees, keyed by formula and options.
///
/// Parsing and building a box tree is the expensive part of showing a
/// formula; painting it is cheap. A host that repaints the same formula on
/// every rebuild (a note-taking list, say) therefore wants the tree kept.
///
/// The cache is an ordinary object, not a global: a host creates one per
/// scope it wants to bound (a document, a screen), passes it to [Math] or
/// [KaTeXEngine], and drops it with that scope. [MathBoxCache.shared] is the
/// default for callers that do not care.
///
/// The key is the formula plus the whole [KatexOptions], so two renders that
/// differ in any layout-relevant input (display mode, width budget, macros,
/// equation counter) never share an entry. Colour is deliberately **not**
/// baked into the options the widgets pass, so recolouring a formula stays a
/// cache hit.
library;

import 'package:katex_dart/katex_dart.dart';

import 'render/text_run_painter.dart';

/// Builds the [KatexOptions] the Flutter widgets render with.
///
/// Complex-script runs are measured with the same `TextPainter` that paints
/// them, so the box tree reserves exactly the space they occupy.
/// [maxWidthEm] is the line-breaking budget in em; `null` never wraps.
KatexOptions flutterKatexOptions({
  bool displayMode = false,
  bool throwOnError = true,
  double? maxWidthEm,
}) => KatexOptions(
  displayMode: displayMode,
  throwOnError: throwOnError,
  maxWidth: maxWidthEm ?? double.infinity,
  measureTextRun: flutterTextRunMeasurer,
);

/// A least-recently-used cache of box trees, keyed on `(tex, options)`.
class MathBoxCache {
  /// Creates a cache holding at most [maxEntries] trees.
  MathBoxCache({this.maxEntries = 64})
    : assert(maxEntries > 0, 'maxEntries must be positive');

  /// The process-wide cache used when a caller passes none.
  static final MathBoxCache shared = MathBoxCache();

  /// The most trees this cache keeps before evicting the least recently used.
  final int maxEntries;

  // A LinkedHashMap, so the first key is always the least recently used.
  final Map<_Key, BoxNode> _entries = <_Key, BoxNode>{};

  /// The number of trees currently held.
  int get length => _entries.length;

  /// Returns the box tree for [tex] under [options], building it on a miss.
  ///
  /// Throws [ParseError] when [tex] cannot be parsed; failures are not cached.
  BoxNode resolve(String tex, KatexOptions options) {
    final key = _Key(tex, options);
    final hit = _entries.remove(key);
    if (hit != null) {
      _entries[key] = hit;
      return hit;
    }
    final box = renderToBox(tex, options: options);
    _entries[key] = box;
    if (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    return box;
  }

  /// Drops every cached tree.
  void clear() => _entries.clear();
}

class _Key {
  const _Key(this.tex, this.options);

  final String tex;
  final KatexOptions options;

  @override
  bool operator ==(Object other) =>
      other is _Key && tex == other.tex && options == other.options;

  @override
  int get hashCode => Object.hash(tex, options);
}
