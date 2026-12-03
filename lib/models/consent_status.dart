class ConsentStatus {
  const ConsentStatus({
    this.pending = false,
    this.required = const <String>[],
    this.version,
    this.fingerprint,
  });

  factory ConsentStatus.fromJson(Map<String, dynamic> json) {
    final required = json['required'];

    return ConsentStatus(
      pending: json['pending'] is bool ? json['pending'] as bool : false,
      required: required is List
          ? <String>[
              for (final document in required)
                if (document is String && document.trim().isNotEmpty) document,
            ]
          : const <String>[],
      version: _asString(json['version']),
      fingerprint: _asString(json['fingerprint']),
    );
  }

  final bool pending;
  final List<String> required;
  final String? version;
  final String? fingerprint;

  ConsentStatus accepted() => ConsentStatus(
        pending: false,
        required: required,
        version: version,
        fingerprint: fingerprint,
      );

  static String? _asString(Object? value) {
    if (value is! String) return null;

    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
