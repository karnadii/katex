/// Lexing/parsing positional information for error reporting.
///
/// Port of KaTeX's `SourceLocation.ts`.
library;

/// A range of the source, for error reporting and for editors that map a parse
/// node back to its LaTeX.
///
/// A node that came out of a macro points into the text of that macro, so check
/// [input] before using the offsets on a source of your own.
final class SourceLocation {
  /// Creates the range from [start] to [end] of [input].
  ///
  /// [origin] tells apart two texts that happen to be equal, such as two uses of
  /// one macro. The lexer passes itself.
  const SourceLocation(this.input, this.start, this.end, {Object? origin})
    : _origin = origin;

  /// The text the offsets count in.
  final String input;

  final Object? _origin;

  /// Start offset in UTF-16 code units, inclusive.
  final int start;

  /// End offset in UTF-16 code units, exclusive.
  final int end;

  /// Merges two locations given in order of appearance.
  ///
  /// - Returns the first one's location if only the [second] is `null`.
  /// - Returns a merged range of the first and the last if both are provided and
  ///   come from the same text.
  /// - Otherwise, returns `null`.
  static SourceLocation? range(SourceLocation? first, SourceLocation? second) {
    if (second == null) {
      return first;
    } else if (first == null ||
        !identical(first._origin, second._origin) ||
        first.input != second.input) {
      return null;
    } else {
      return SourceLocation(
        first.input,
        first.start,
        second.end,
        origin: first._origin,
      );
    }
  }
}
