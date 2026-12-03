import 'package:app/models/radio_station.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RadioStation.fromJson', () {
    test('parses all fields', () {
      final json = {
        'id': 'station-1',
        'name': 'Jazz FM',
        'url': 'https://stream.jazzfm.com/live',
        'logo': 'https://example.com/logo.png',
        'description': 'Smooth jazz all day',
        'is_public': true,
      };

      final station = RadioStation.fromJson(json);

      expect(station.id, 'station-1');
      expect(station.name, 'Jazz FM');
      expect(station.url, 'https://stream.jazzfm.com/live');
      expect(station.logo, 'https://example.com/logo.png');
      expect(station.description, 'Smooth jazz all day');
      expect(station.isPublic, isTrue);
    });

    test('handles null optional fields', () {
      final json = {
        'id': 'station-2',
        'name': 'Rock Radio',
        'url': 'https://stream.rock.com/live',
        'logo': null,
        'description': null,
        'is_public': false,
      };

      final station = RadioStation.fromJson(json);

      expect(station.logo, isNull);
      expect(station.description, isNull);
      expect(station.isPublic, isFalse);
    });

    test('parses canEdit and canDelete from permissions', () {
      final json = {
        'id': 'station-perm',
        'name': 'Perm',
        'url': 'https://stream.example.com/live',
        'permissions': {'edit': true, 'delete': true},
      };

      final station = RadioStation.fromJson(json);
      expect(station.canEdit, isTrue);
      expect(station.canDelete, isTrue);
    });

    test('honors per-action permission flags independently', () {
      final json = {
        'id': 'station-perm-mixed',
        'name': 'Mixed',
        'url': 'https://stream.example.com/live',
        'permissions': {'edit': true, 'delete': false},
      };

      final station = RadioStation.fromJson(json);
      expect(station.canEdit, isTrue);
      expect(station.canDelete, isFalse);
    });

    test('defaults canEdit/canDelete to false when permissions is absent', () {
      final json = {
        'id': 'station-old',
        'name': 'Old Server',
        'url': 'https://stream.example.com/live',
      };

      final station = RadioStation.fromJson(json);
      expect(station.canEdit, isFalse);
      expect(station.canDelete, isFalse);
    });

    test('defaults to false when permissions keys are missing or non-bool', () {
      final json = {
        'id': 'station-partial',
        'name': 'Partial',
        'url': 'https://stream.example.com/live',
        'permissions': {'edit': null},
      };

      final station = RadioStation.fromJson(json);
      expect(station.canEdit, isFalse);
      expect(station.canDelete, isFalse);
    });

    test('parses favorite from JSON', () {
      final json = {
        'id': 'station-fav',
        'name': 'Loved',
        'url': 'https://stream.example.com/live',
        'favorite': true,
      };

      expect(RadioStation.fromJson(json).favorite, isTrue);
    });

    test('defaults favorite to false when missing or non-bool', () {
      expect(
        RadioStation.fromJson({
          'id': 's',
          'name': 'X',
          'url': 'https://stream.example.com/live',
        }).favorite,
        isFalse,
      );
      expect(
        RadioStation.fromJson({
          'id': 's',
          'name': 'X',
          'url': 'https://stream.example.com/live',
          'favorite': null,
        }).favorite,
        isFalse,
      );
    });
  });

  group('RadioStation.fake', () {
    test('generates a valid station', () {
      final station = RadioStation.fake();
      expect(station.id, isNotEmpty);
      expect(station.name, isNotEmpty);
      expect(station.url, isNotEmpty);
    });

    test('respects custom parameters', () {
      final station = RadioStation.fake(
        name: 'My Station',
        url: 'https://my.stream/live',
      );
      expect(station.name, 'My Station');
      expect(station.url, 'https://my.stream/live');
    });
  });

  group('homepage and stream origins', () {
    test('parses homepage_url and created_at', () {
      final station = RadioStation.fromJson({
        'id': 's-hp',
        'name': 'Home FM',
        'url': 'https://stream.example.com/live',
        'homepage_url': 'https://home.example.com',
        'created_at': '2026-01-02T03:04:05+00:00',
      });

      expect(station.homepageUrl, 'https://home.example.com');
      expect(station.createdAt, DateTime.utc(2026, 1, 2, 3, 4, 5));
    });

    test('keeps null homepage and ignores a non-string value', () {
      final nullHomepage = RadioStation.fromJson({
        'id': 's-hp-null',
        'name': 'Home FM',
        'url': 'https://stream.example.com/live',
        'homepage_url': null,
      });
      final badHomepage = RadioStation.fromJson({
        'id': 's-hp-bad',
        'name': 'Home FM',
        'url': 'https://stream.example.com/live',
        'homepage_url': 42,
      });

      expect(nullHomepage.homepageUrl, isNull);
      expect(badHomepage.homepageUrl, isNull);
    });

    test('parses stream_origins list', () {
      final station = RadioStation.fromJson({
        'id': 's-origins',
        'name': 'Origins FM',
        'url': 'https://stream.example.com/live',
        'stream_origins': ['https://a.example.com', 'https://b.example.com'],
      });

      expect(station.streamOrigins, [
        'https://a.example.com',
        'https://b.example.com',
      ]);
    });

    test('defaults stream_origins to an empty list when null or malformed', () {
      final nullOrigins = RadioStation.fromJson({
        'id': 's-origins-null',
        'name': 'Origins FM',
        'url': 'https://stream.example.com/live',
        'stream_origins': null,
      });
      final malformed = RadioStation.fromJson({
        'id': 's-origins-bad',
        'name': 'Origins FM',
        'url': 'https://stream.example.com/live',
        'stream_origins': 'not-a-list',
      });

      expect(nullOrigins.streamOrigins, isEmpty);
      expect(malformed.streamOrigins, isEmpty);
    });
  });

  group('RadioStation serialization', () {
    test('round-trips every contract field through toJson', () {
      final station = RadioStation(
        id: 's-json',
        name: 'Roundtrip FM',
        url: 'https://stream.example.com/live',
        logo: 'https://example.com/logo.png',
        description: 'All day',
        homepageUrl: 'https://home.example.com',
        streamOrigins: ['https://origin.example.com'],
        createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
        isPublic: true,
        canEdit: true,
        canDelete: false,
        favorite: true,
      );

      final json = station.toJson();

      expect(json['type'], 'radio-stations');
      expect(json['homepage_url'], 'https://home.example.com');
      expect(json['stream_origins'], ['https://origin.example.com']);
      expect(json['created_at'], '2026-01-02T03:04:05.000Z');
      expect(json['is_public'], isTrue);
      expect(json['favorite'], isTrue);
      expect(json['permissions'], {'edit': true, 'delete': false});
    });

    test('merge copies the remote fields onto the current station', () {
      final local = RadioStation(
        id: 's-merge',
        name: 'Old name',
        url: 'https://old.example.com/live',
        streamOrigins: ['https://old-origin.example.com'],
      );
      final remote = RadioStation(
        id: 's-merge',
        name: 'New name',
        url: 'https://new.example.com/live',
        homepageUrl: 'https://new.example.com',
        streamOrigins: ['https://new-origin.example.com'],
        createdAt: DateTime.utc(2026, 5, 6),
        isPublic: true,
        canEdit: true,
        canDelete: true,
        favorite: true,
      );

      final merged = local.merge(remote);

      expect(identical(merged, local), isTrue);
      expect(local.name, 'New name');
      expect(local.url, 'https://new.example.com/live');
      expect(local.homepageUrl, 'https://new.example.com');
      expect(local.streamOrigins, ['https://new-origin.example.com']);
      expect(local.createdAt, DateTime.utc(2026, 5, 6));
      expect(local.isPublic, isTrue);
      expect(local.canEdit, isTrue);
      expect(local.canDelete, isTrue);
      expect(local.favorite, isTrue);
    });
  });
}
