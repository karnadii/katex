/// The main error thrown by KaTeX functions when something has gone wrong.
///
/// Port of KaTeX's `ParseError.ts`.
library;

import 'package:katex_layout/src/parse/source_location.dart';

/// The error thrown by KaTeX functions when parsing/lexing fails.
///
/// Tells a mistake in the LaTeX, which a user can correct, from a bug.
final class KatexParseException implements Exception {
  /// Creates an error about the source at [loc], if that is known.
  factory KatexParseException(String message, {SourceLocation? loc}) {
    var error = 'KaTeX parse error: $message';
    int? start;
    int? end;

    if (loc != null && loc.start <= loc.end) {
      // If we have the input and a position, make the error a bit fancier.
      final input = loc.input;

      start = loc.start;
      end = loc.end;
      if (start == input.length) {
        error += ' at end of input: ';
      } else {
        error += ' at position ${start + 1}: ';
      }

      // Underline token in question using combining underscores.
      const combiningLowLine = '̲';
      final underlined = input
          .substring(start, end)
          .split('')
          .map((c) => '$c$combiningLowLine')
          .join();

      // Extract some context from the input and add it to the error.
      final String left;
      if (start > 15) {
        left = '…${input.substring(start - 15, start)}';
      } else {
        left = input.substring(0, start);
      }
      final String right;
      if (end + 15 < input.length) {
        right = '${input.substring(end, end + 15)}…';
      } else {
        right = input.substring(end);
      }
      error += '$left$underlined$right';
    }

    return KatexParseException._(
      message: error,
      rawMessage: message,
      position: start,
      length: (start != null && end != null) ? end - start : null,
    );
  }

  KatexParseException._({
    required this.message,
    required this.rawMessage,
    this.position,
    this.length,
  });

  /// The full, contextualized error message (prefixed with
  /// `"KaTeX parse error: "` and, when available, source context).
  final String message;

  /// The underlying error message without any context added.
  final String rawMessage;

  /// Where the error starts in the source, in UTF-16 code units, if known.
  final int? position;

  /// How long the affected text is, in UTF-16 code units, if known.
  final int? length;

  @override
  String toString() => message;
}
