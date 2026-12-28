/// The typed forms of KaTeX's `strict` and `trust` options.
library;

import 'package:katex_layout/src/parse/token.dart';
import 'package:meta/meta.dart';

/// What to do with input that KaTeX accepts and LaTeX does not.
@immutable
final class KatexStrict {
  const KatexStrict._(this._name) : _decide = null;

  /// Decides for each kind of input. [decide] must return one of [ignore],
  /// [warn] and [error].
  const KatexStrict.when(
    KatexStrict Function(KatexStrictDetails details) decide,
  ) : _name = 'when',
      _decide = decide;

  /// Accept the input silently. This is the default.
  static const KatexStrict ignore = KatexStrict._('ignore');

  /// Accept the input and print a warning.
  static const KatexStrict warn = KatexStrict._('warn');

  /// Reject the input with a `KatexParseException`.
  static const KatexStrict error = KatexStrict._('error');

  final String _name;
  final KatexStrict Function(KatexStrictDetails details)? _decide;

  @override
  bool operator ==(Object other) =>
      other is KatexStrict && other._name == _name && other._decide == _decide;

  @override
  int get hashCode => Object.hash(_name, _decide);

  @override
  String toString() => 'KatexStrict.$_name';
}

/// The input a [KatexStrict.when] decides on.
@immutable
final class KatexStrictDetails {
  /// Describes input that LaTeX rejects.
  const KatexStrictDetails({
    required this.code,
    required this.message,
    this.position,
  });

  /// KaTeX's code for this kind of input, such as `unicodeTextInMathMode`.
  final String code;

  /// An explanation for people.
  final String message;

  /// Where the input starts in the source, in UTF-16 code units, if known.
  final int? position;
}

/// Which commands that reach outside of the formula may run: `\href`, `\url`,
/// `\includegraphics` and the `\html…` family.
///
/// A command that is not trusted shows its name in red. Only trust input whose
/// author you trust.
@immutable
final class KatexTrust {
  const KatexTrust._(this._name) : _decide = null;

  /// Decides for each use of such a command.
  ///
  /// ```dart
  /// KatexTrust.when((request) => request.protocol == 'https')
  /// ```
  const KatexTrust.when(bool Function(KatexTrustRequest request) decide)
    : _name = 'when',
      _decide = decide;

  /// Trust nothing. This is the default.
  static const KatexTrust none = KatexTrust._('none');

  /// Trust every command.
  static const KatexTrust all = KatexTrust._('all');

  final String _name;
  final bool Function(KatexTrustRequest request)? _decide;

  @override
  bool operator ==(Object other) =>
      other is KatexTrust && other._name == _name && other._decide == _decide;

  @override
  int get hashCode => Object.hash(_name, _decide);

  @override
  String toString() => 'KatexTrust.$_name';
}

/// The command a [KatexTrust.when] decides on.
@immutable
final class KatexTrustRequest {
  /// Describes one use of [command].
  const KatexTrustRequest({
    required this.command,
    this.url,
    this.protocol,
    this.attributes = const <String, String>{},
  });

  /// The command with its backslash, such as `\href`.
  final String command;

  /// The address of `\href`, `\url` and `\includegraphics`.
  final String? url;

  /// The protocol of [url] in lower case, or `_relative` if it has none.
  final String? protocol;

  /// The HTML attributes the `\html…` commands set, such as `id` or `data-x`.
  final Map<String, String> attributes;
}

/// The form of [strict] the parser takes.
Object strictSetting(KatexStrict strict) {
  final decide = strict._decide;
  if (decide == null) return strict._name;
  return (String code, String message, Token? token) {
    final answer = decide(
      KatexStrictDetails(
        code: code,
        message: message,
        position: token?.loc?.start,
      ),
    );
    if (answer._decide != null) {
      throw ArgumentError.value(
        answer,
        'decide',
        'must return ignore, warn or error',
      );
    }
    return answer._name;
  };
}

/// The form of [trust] the parser takes.
Object trustSetting(KatexTrust trust) {
  final decide = trust._decide;
  if (decide == null) return trust == KatexTrust.all;
  return (Map<String, Object?> context) => decide(
    KatexTrustRequest(
      command: context['command']! as String,
      url: context['url'] as String?,
      protocol: context['protocol'] as String?,
      attributes: Map<String, String>.unmodifiable({
        for (final name in const ['class', 'id', 'style'])
          if (context[name] case final String value) name: value,
        ...?context['attributes'] as Map<String, String>?,
      }),
    ),
  );
}
