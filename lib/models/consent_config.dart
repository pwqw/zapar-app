class ConsentLink {
  const ConsentLink({this.url, this.state});

  factory ConsentLink.fromJson(Object? json) {
    if (json is! Map) return const ConsentLink();

    return ConsentLink(
      url: _asString(json['url']),
      state: _asString(json['state']),
    );
  }

  final String? url;
  final String? state;

  bool get isUsable => url != null && state == 'ok';
}

class ConsentConfig {
  const ConsentConfig({
    this.configured = false,
    this.version,
    this.fingerprint,
    this.terms = const ConsentLink(),
    this.privacy = const ConsentLink(),
    this.termsText,
    this.privacyText,
  });

  factory ConsentConfig.fromJson(Map<String, dynamic> json) {
    final links = json['links'];
    final texts = json['texts'];

    return ConsentConfig(
      configured: _asBool(json['configured']),
      version: _asString(json['version']),
      fingerprint: _asString(json['fingerprint']),
      terms: ConsentLink.fromJson(links is Map ? links['terms'] : null),
      privacy: ConsentLink.fromJson(links is Map ? links['privacy'] : null),
      termsText: _asString(texts is Map ? texts['terms'] : null),
      privacyText: _asString(texts is Map ? texts['privacy'] : null),
    );
  }

  final bool configured;
  final String? version;
  final String? fingerprint;
  final ConsentLink terms;
  final ConsentLink privacy;
  final String? termsText;
  final String? privacyText;

  String? get termsUrl => terms.url;

  String? get privacyUrl => privacy.url;

  bool get hasUsableLinks => terms.isUsable && privacy.isUsable;
}

bool _asBool(Object? value) => value is bool ? value : false;

String? _asString(Object? value) {
  if (value is! String) return null;

  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
