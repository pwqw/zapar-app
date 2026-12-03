import 'dart:convert';

import 'package:app/providers/consent_provider.dart';
import 'package:app/utils/api_request.dart' as api;
import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/api_test_setup.dart';

void main() {
  setUpAll(initApiTestEnvironment);
  setUp(setUpApiTest);
  tearDown(() {
    api.onConsentRequired = null;
    tearDownApiTest();
  });

  test('load parses the configuration and the status', () async {
    final requested = <String>[];
    api.setHttpClientForTesting(MockClient((request) async {
      requested.add(request.url.path);

      if (request.url.path.endsWith('/consent/config')) {
        return http.Response(
          jsonEncode({
            'configured': true,
            'version': '2026-12-01',
            'fingerprint': 'abc123',
            'links': {
              'terms': {
                'url': 'https://zap.ar/terms',
                'state': 'ok',
              },
              'privacy': {
                'url': 'https://zap.ar/privacy',
                'state': 'ok',
              },
            },
            'texts': {
              'terms': 'Terms text',
              'privacy': 'Privacy text',
            },
          }),
          200,
        );
      }

      return http.Response(
        jsonEncode({
          'pending': true,
          'required': ['terms', 'privacy'],
          'version': '2026-12-01',
          'fingerprint': 'abc123',
        }),
        200,
      );
    }));

    final provider = ConsentProvider();
    addTearDown(provider.dispose);

    await provider.load();

    expect(requested, ['/api/consent/config', '/api/consent/status']);
    expect(provider.config?.configured, isTrue);
    expect(provider.config?.termsUrl, 'https://zap.ar/terms');
    expect(provider.config?.privacyUrl, 'https://zap.ar/privacy');
    expect(provider.config?.version, '2026-12-01');
    expect(provider.config?.fingerprint, 'abc123');
    expect(provider.isPending, isTrue);
    expect(provider.status?.required, ['terms', 'privacy']);
    expect(provider.checking, isFalse);
    expect(provider.error, isNull);
  });

  test('load skips the status for an unauthenticated session', () async {
    preferences.apiToken = null;

    var requests = 0;
    api.setHttpClientForTesting(MockClient((_) async {
      requests++;
      return http.Response(jsonEncode({'configured': false}), 200);
    }));

    final provider = ConsentProvider();
    addTearDown(provider.dispose);

    await provider.load();

    expect(requests, 1);
    expect(provider.config?.configured, isFalse);
    expect(provider.status, isNull);
    expect(provider.isPending, isFalse);
  });

  test('accept sends both documents and clears the pending state', () async {
    final client = CapturingClient();
    client.install();

    final provider = ConsentProvider();
    addTearDown(provider.dispose);

    client.willReturn(json: {
      'configured': true,
      'version': '2026-12-01',
      'fingerprint': 'abc123',
      'pending': true,
      'links': {
        'terms': {'url': 'https://zap.ar/terms', 'state': 'ok'},
        'privacy': {'url': 'https://zap.ar/privacy', 'state': 'ok'},
      },
    });
    await provider.load();
    expect(provider.isPending, isTrue);

    client.willReturn(json: {
      'pending': false,
      'accepted_at': '2026-12-03T10:00:00Z',
    });

    final accepted = await provider.accept();

    expect(accepted, isTrue);
    expect(provider.isPending, isFalse);
    expect(provider.error, isNull);
    expect(client.requests.last.method, 'POST');
    expect(
      client.requests.last.url,
      'https://koel.test/api/consent/accept',
    );
    expect(client.requests.last.jsonBody, {
      'terms': true,
      'privacy': true,
    });
  });

  test('accept fails without a usable configuration', () async {
    final provider = ConsentProvider();
    addTearDown(provider.dispose);

    final accepted = await provider.accept();

    expect(accepted, isFalse);
    expect(provider.error, isNotNull);
  });

  test('a consent_required 403 invokes the gate callback', () async {
    preferences.apiToken = null;
    var calls = 0;
    api.onConsentRequired = () => calls++;

    final client = CapturingClient();
    client.install();
    client.willReturnRaw(
      status: 403,
      body: jsonEncode({
        'message': 'Consent required',
        'code': 'consent_required',
      }),
    );

    final provider = ConsentProvider();
    addTearDown(provider.dispose);

    await provider.load();

    expect(calls, 1);
    expect(provider.config, isNull);
    expect(provider.error, isNotNull);
  });

  test('a non-consent 403 does not invoke the gate callback', () async {
    preferences.apiToken = null;
    var calls = 0;
    api.onConsentRequired = () => calls++;

    final client = CapturingClient();
    client.install();
    client.willReturnRaw(
        status: 403, body: jsonEncode({'message': 'Forbidden'}));

    final provider = ConsentProvider();
    addTearDown(provider.dispose);

    await provider.load();

    expect(calls, 0);
  });

  test('a network error leaves the previous pending state intact', () async {
    var online = true;
    api.setHttpClientForTesting(MockClient((request) async {
      if (!online) throw http.ClientException('offline');

      if (request.url.path.endsWith('/consent/config')) {
        return http.Response(
          jsonEncode({
            'configured': true,
            'version': '1',
            'fingerprint': 'fp',
            'links': {
              'terms': {'url': 'https://zap.ar/terms', 'state': 'ok'},
              'privacy': {'url': 'https://zap.ar/privacy', 'state': 'ok'},
            },
          }),
          200,
        );
      }

      return http.Response(
        jsonEncode({
          'pending': true,
          'required': ['terms', 'privacy']
        }),
        200,
      );
    }));

    final provider = ConsentProvider();
    addTearDown(provider.dispose);

    await provider.load();
    expect(provider.isPending, isTrue);

    online = false;
    await provider.load();

    expect(provider.isPending, isTrue);
    expect(provider.error, isNotNull);
    expect(provider.checking, isFalse);
  });

  test('a config failure never breaks the session', () async {
    api.setHttpClientForTesting(
      MockClient((_) async => throw http.ClientException('offline')),
    );

    final provider = ConsentProvider();
    addTearDown(provider.dispose);

    await provider.load();

    expect(provider.config, isNull);
    expect(provider.status, isNull);
    expect(provider.isPending, isFalse);
    expect(provider.error, isNotNull);
    expect(provider.checking, isFalse);
  });

  test('showGate refuses a duplicate push until it is hidden', () {
    final provider = ConsentProvider();
    addTearDown(provider.dispose);

    expect(provider.showGate(), isTrue);
    expect(provider.showGate(), isFalse);

    provider.hideGate();
    expect(provider.showGate(), isTrue);
  });
}
