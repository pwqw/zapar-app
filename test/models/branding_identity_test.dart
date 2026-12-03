import 'package:app/models/branding_identity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BrandingIdentity.fromJson', () {
    test('parses every field', () {
      final identity = BrandingIdentity.fromJson({
        'name': 'Zapar',
        'description': 'Música para todos',
        'logo': 'https://zap.ar/img/logo.png',
        'cover': 'https://zap.ar/img/cover.jpg',
        'favicon': 'https://zap.ar/img/favicon.ico',
        'share_image': 'https://zap.ar/img/share.png',
        'accent_color': '#19D163',
        'has_custom': {
          'logo': true,
          'cover': false,
          'favicon': true,
          'share_image': false,
        },
      });

      expect(identity.name, 'Zapar');
      expect(identity.description, 'Música para todos');
      expect(identity.logo, 'https://zap.ar/img/logo.png');
      expect(identity.cover, 'https://zap.ar/img/cover.jpg');
      expect(identity.favicon, 'https://zap.ar/img/favicon.ico');
      expect(identity.shareImage, 'https://zap.ar/img/share.png');
      expect(identity.accentColor, '#19D163');
      expect(identity.hasCustom, {
        'logo': true,
        'cover': false,
        'favicon': true,
        'share_image': false,
      });
    });

    test('accepts camelCase aliases', () {
      final identity = BrandingIdentity.fromJson({
        'shareImage': 'https://zap.ar/share.png',
        'accentColor': '#BF2043',
        'hasCustom': {'logo': true},
      });

      expect(identity.shareImage, 'https://zap.ar/share.png');
      expect(identity.accentColor, '#BF2043');
      expect(identity.hasCustom, {'logo': true});
    });

    test('keeps nulls when fields are absent', () {
      final identity = BrandingIdentity.fromJson({});

      expect(identity.name, isNull);
      expect(identity.description, isNull);
      expect(identity.logo, isNull);
      expect(identity.cover, isNull);
      expect(identity.favicon, isNull);
      expect(identity.shareImage, isNull);
      expect(identity.accentColor, isNull);
      expect(identity.hasCustom, isEmpty);
    });

    test('ignores null, empty and wrongly typed values', () {
      final identity = BrandingIdentity.fromJson({
        'name': null,
        'description': '   ',
        'logo': 42,
        'cover': '',
        'favicon': null,
        'share_image': false,
        'accent_color': [],
        'has_custom': {
          'logo': true,
          'cover': 'yes',
          'favicon': null,
          'share_image': false,
          7: true,
        },
      });

      expect(identity.name, isNull);
      expect(identity.description, isNull);
      expect(identity.logo, isNull);
      expect(identity.cover, isNull);
      expect(identity.favicon, isNull);
      expect(identity.shareImage, isNull);
      expect(identity.accentColor, isNull);
      expect(identity.hasCustom, {
        'logo': true,
        'share_image': false,
      });
    });

    test('ignores a has_custom value that is not a map', () {
      final identity = BrandingIdentity.fromJson({'has_custom': true});

      expect(identity.hasCustom, isEmpty);
    });
  });
}
