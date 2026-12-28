import 'package:flutter/widgets.dart';

/// Builds what is shown in place of a formula that cannot be rendered.
typedef MathErrorBuilder = Widget Function(
  BuildContext context,
  MathErrorDetails details,
);

/// What went wrong with a formula, for a [MathErrorBuilder].
@immutable
final class MathErrorDetails {
  /// Creates the details. The widgets do this; it is public for your tests.
  const MathErrorDetails({required this.tex, required this.error});

  /// The LaTeX source that was given to the widget.
  final String tex;

  /// What was thrown: a `KatexParseException` if [tex] is not valid.
  final Object error;

  @override
  String toString() => 'MathErrorDetails($tex, $error)';
}
