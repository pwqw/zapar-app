class BrandingIdentity {
  const BrandingIdentity({
    this.name,
    this.description,
    this.logo,
    this.cover,
    this.favicon,
    this.shareImage,
    this.accentColor,
    this.hasCustom = const <String, bool>{},
  });

  factory BrandingIdentity.fromJson(Map<String, dynamic> json) {
    return BrandingIdentity(
      name: _asString(json['name']),
      description: _asString(json['description']),
      logo: _asString(json['logo']),
      cover: _asString(json['cover']),
      favicon: _asString(json['favicon']),
      shareImage:
          _asString(json['share_image']) ?? _asString(json['shareImage']),
      accentColor:
          _asString(json['accent_color']) ?? _asString(json['accentColor']),
      hasCustom: _asBoolMap(json['has_custom'] ?? json['hasCustom']),
    );
  }

  final String? name;
  final String? description;
  final String? logo;
  final String? cover;
  final String? favicon;
  final String? shareImage;
  final String? accentColor;
  final Map<String, bool> hasCustom;

  static String? _asString(Object? value) {
    if (value is! String) return null;

    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static Map<String, bool> _asBoolMap(Object? value) {
    if (value is! Map) return const <String, bool>{};

    return <String, bool>{
      for (final entry in value.entries)
        if (entry.key is String && entry.value is bool)
          entry.key as String: entry.value as bool,
    };
  }
}
