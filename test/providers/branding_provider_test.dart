import 'dart:convert';

import 'package:app/providers/branding_provider.dart';
import 'package:app/utils/api_request.dart' as api;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/api_test_setup.dart';

void main() {
  setUpAll(initApiTestEnvironment);
  setUp(setUpApiTest);
  tearDown(tearDownApiTest);

  test('load parses the identity and notifies once', () async {
    Uri? requested;
    api.setHttpClientForTesting(
      MockClient((request) async {
        requested = request.url;
        return http.Response(
          jsonEncode({
            'name': 'Zapar FM',
            'description': 'La radio de casa',
            'logo': 'https://cdn.zap.ar/logo.png',
            'cover': 'https://cdn.zap.ar/cover.jpg',
            'favicon': 'https://cdn.zap.ar/favicon.ico',
            'share_image': 'https://cdn.zap.ar/share.png',
            'accent_color': '#19D163',
            'has_custom': {'logo': true},
          }),
          200,
        );
      }),
    );

    final provider = BrandingProvider();
    var notifications = 0;
    provider.addListener(() => notifications++);

    await provider.load();

    expect(
      requested,
      Uri.parse('https://koel.test/api/settings/branding-identity'),
    );
    expect(provider.isLoaded, isTrue);
    expect(provider.displayName, 'Zapar FM');
    expect(provider.description, 'La radio de casa');
    expect(provider.logoUrl, 'https://cdn.zap.ar/logo.png');
    expect(provider.identity?.cover, 'https://cdn.zap.ar/cover.jpg');
    expect(provider.identity?.accentColor, '#19D163');
    expect(provider.identity?.hasCustom, {'logo': true});
    expect(notifications, 1);
  });

  test('load falls back to the app name on a 404', () async {
    api.setHttpClientForTesting(
      MockClient((_) async => http.Response('{"message": "Not found"}', 404)),
    );

    final provider = BrandingProvider();
    await provider.load();

    expect(provider.identity, isNull);
    expect(provider.isLoaded, isFalse);
    expect(provider.displayName, 'Zapar');
    expect(provider.logoUrl, isNull);
  });

  test('load falls back to the app name on a 500', () async {
    api.setHttpClientForTesting(
      MockClient((_) async => http.Response('Server error', 500)),
    );

    final provider = BrandingProvider();
    await provider.load();

    expect(provider.identity, isNull);
    expect(provider.displayName, 'Zapar');
  });

  test('load falls back to the app name on invalid JSON', () async {
    api.setHttpClientForTesting(
      MockClient((_) async => http.Response('not json', 200)),
    );

    final provider = BrandingProvider();
    await provider.load();

    expect(provider.identity, isNull);
    expect(provider.isLoaded, isFalse);
    expect(provider.displayName, 'Zapar');
  });

  test('a completed load is not repeated', () async {
    var requests = 0;
    api.setHttpClientForTesting(
      MockClient((_) async {
        requests++;
        return http.Response(jsonEncode({'name': 'Zapar'}), 200);
      }),
    );

    final provider = BrandingProvider();
    await provider.load();
    await provider.load();

    expect(requests, 1);
  });

  test('concurrent loads issue a single request', () async {
    var requests = 0;
    api.setHttpClientForTesting(
      MockClient((_) async {
        requests++;
        return http.Response(jsonEncode({'name': 'Zapar'}), 200);
      }),
    );

    final provider = BrandingProvider();
    await Future.wait([provider.load(), provider.load()]);

    expect(requests, 1);
    expect(provider.displayName, 'Zapar');
  });
}
