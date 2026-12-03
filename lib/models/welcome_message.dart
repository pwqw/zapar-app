class WelcomeVariable {
  const WelcomeVariable({required this.name, this.url});

  final String name;
  final String? url;

  static WelcomeVariable? fromJson(Object? json) {
    if (json is! Map) return null;

    final name = _asString(json['name']);
    if (name == null) return null;

    return WelcomeVariable(name: name, url: _asString(json['url']));
  }

  static String? _asString(Object? value) {
    if (value is! String) return null;

    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

class WelcomeMessage {
  const WelcomeMessage({
    this.body,
    this.variables = const <WelcomeVariable>[],
  });

  static const WelcomeMessage empty = WelcomeMessage();

  final String? body;
  final List<WelcomeVariable> variables;

  bool get isEmpty => body == null || body!.trim().isEmpty;

  factory WelcomeMessage.fromJson(Object? json) {
    if (json is! Map) return empty;

    final rawVariables = json['variables'];
    final variables = <WelcomeVariable>[];

    if (rawVariables is List) {
      for (final entry in rawVariables) {
        final variable = WelcomeVariable.fromJson(entry);
        if (variable != null) variables.add(variable);
      }
    }

    final rawBody = json['body'];

    return WelcomeMessage(
      body: rawBody is String ? rawBody : null,
      variables: List<WelcomeVariable>.unmodifiable(variables),
    );
  }
}
