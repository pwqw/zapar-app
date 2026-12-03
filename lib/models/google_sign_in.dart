class SsoUser {
  const SsoUser({this.provider, this.id, this.email, this.name, this.avatar});

  factory SsoUser.fromJson(Object? json) {
    if (json is! Map) return const SsoUser();

    return SsoUser(
      provider: _asString(json['provider']),
      id: _asString(json['id']),
      email: _asString(json['email']),
      name: _asString(json['name']),
      avatar: _asString(json['avatar']),
    );
  }

  final String? provider;
  final String? id;
  final String? email;
  final String? name;
  final String? avatar;
}

class LegalUrls {
  const LegalUrls({this.termsUrl, this.privacyUrl});

  factory LegalUrls.fromJson(Object? json) {
    if (json is! Map) return const LegalUrls();

    return LegalUrls(
      termsUrl: _asString(json['terms_url']),
      privacyUrl: _asString(json['privacy_url']),
    );
  }

  final String? termsUrl;
  final String? privacyUrl;

  Uri? resolve(String? path, String host) {
    if (path == null) return null;

    final uri = Uri.tryParse(path);
    if (uri == null) return null;
    if (uri.hasScheme) return uri;

    final base = Uri.tryParse(host);
    return base == null ? uri : base.resolveUri(uri);
  }
}

String? _asString(Object? value) {
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  if (value is num) return value.toString();

  return null;
}
