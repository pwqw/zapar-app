import 'dart:async';

import 'package:app/providers/welcome_message_provider.dart';
import 'package:app/utils/api_request.dart' as api;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/api_test_setup.dart';

void main() {
  late CapturingClient client;
  late WelcomeMessageProvider provider;

  setUpAll(() async => await initApiTestEnvironment());

  setUp(() {
    client = CapturingClient();
    client.install();
    setUpApiTest();
    provider = WelcomeMessageProvider();
  });

  tearDown(tearDownApiTest);

  test('load fetches the public welcome message and parses it', () async {
    client.willReturn(
      json: {
        'body': '<p>Hola {name}</p>',
        'variables': [
          {'name': 'name', 'url': 'https://zap.ar'},
        ],
      },
    );

    await provider.load();

    expect(client.requests, hasLength(1));
    final request = client.requests.single;
    expect(request.method, 'GET');
    expect(Uri.parse(request.url).path, '/api/welcome-message');
    expect(request.headers.containsKey('authorization'), isFalse);
    expect(provider.loading, isFalse);
    expect(provider.error, isNull);
    expect(provider.isLoaded, isTrue);
    expect(provider.message?.body, '<p>Hola {name}</p>');
    expect(provider.message?.variables.single.name, 'name');
  });

  test('an empty payload loads an empty message', () async {
    client.willReturn(json: {'body': null, 'variables': <Object>[]});

    await provider.load();

    expect(provider.isLoaded, isTrue);
    expect(provider.message?.isEmpty, isTrue);
    expect(provider.error, isNull);
  });

  test('a successful load is cached', () async {
    client.willReturn(json: {'body': 'Hola'});

    await provider.load();
    await provider.load();

    expect(client.requests, hasLength(1));
  });

  test('force refetches after a successful load', () async {
    client.willReturn(json: {'body': 'Hola'});

    await provider.load();
    await provider.load(force: true);

    expect(client.requests, hasLength(2));
  });

  test('concurrent loads issue a single request', () async {
    client.willReturn(json: {'body': 'Hola'});

    await Future.wait([provider.load(), provider.load(), provider.load()]);

    expect(client.requests, hasLength(1));
    expect(provider.message?.body, 'Hola');
  });

  test('a failure is stored and does not throw', () async {
    client.willReturn(status: 500, json: {'message': 'Server error'});

    await provider.load();

    expect(provider.error, isNotNull);
    expect(provider.message, isNull);
    expect(provider.loading, isFalse);
    expect(provider.isLoaded, isFalse);
  });

  test('a failed load retries on the next call', () async {
    client.willReturn(status: 500, json: {'message': 'Server error'});
    await provider.load();

    client.willReturn(json: {'body': 'Hola'});
    await provider.load();

    expect(client.requests, hasLength(2));
    expect(provider.message?.body, 'Hola');
    expect(provider.error, isNull);
  });

  test('a non-object payload is an error and retries', () async {
    client.willReturnRaw(body: 'not json');

    await provider.load();

    expect(provider.error, isNotNull);
    expect(provider.isLoaded, isFalse);

    client.willReturn(json: {'body': 'Hola'});
    await provider.load();

    expect(client.requests, hasLength(2));
    expect(provider.message?.body, 'Hola');
    expect(provider.error, isNull);
  });

  test('clear resets the cache', () async {
    client.willReturn(json: {'body': 'Hola'});
    await provider.load();

    provider.clear();
    expect(provider.message, isNull);
    expect(provider.isLoaded, isFalse);
    expect(provider.error, isNull);

    await provider.load();
    expect(client.requests, hasLength(2));
  });

  test('clear during a load drops the in-flight response', () async {
    final gate = Completer<void>();
    api.setHttpClientForTesting(
      MockClient((request) async {
        await gate.future;
        return http.Response('{"body":"Hola"}', 200);
      }),
    );

    final pending = provider.load();
    provider.clear();
    gate.complete();
    await pending;

    expect(provider.message, isNull);
    expect(provider.isLoaded, isFalse);
    expect(provider.loading, isFalse);

    client.install();
    client.willReturn(json: {'body': 'Hola'});
    await provider.load();

    expect(client.requests, hasLength(1));
    expect(provider.message?.body, 'Hola');
  });
}
