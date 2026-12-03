import 'dart:convert';

import 'package:app/exceptions/exceptions.dart';
import 'package:app/models/user.dart';
import 'package:app/providers/auth_provider.dart';
import 'package:app/services/google_sign_in_service.dart';
import 'package:app/utils/api_request.dart' as api;
import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/api_test_setup.dart';

void main() {
  late AuthProvider auth;
  late CapturingClient client;

  setUpAll(() async => await initApiTestEnvironment());

  setUp(() {
    auth = AuthProvider();
    client = CapturingClient();
    client.install();
    setUpApiTest();
    preferences.apiToken = null;
    preferences.audioToken = null;
  });

  tearDown(() {
    api.onAnonymousSessionExpired = null;
    tearDownApiTest();
  });

  group('login', () {
    test(
      'stores the composite token and returns null on a normal login',
      () async {
        client.willReturn(json: {'token': 'api-tok', 'audio-token': 'aud-tok'});

        final challenge = await auth.login(
          host: 'https://koel.test',
          email: 'user@koel.test',
          password: 'secret',
        );

        expect(challenge, isNull);
        expect(preferences.apiToken, 'api-tok');
        expect(preferences.audioToken, 'aud-tok');

        final request = client.requests.single;
        expect(request.url, 'https://koel.test/api/me');
        expect(request.method, 'POST');
        expect(request.jsonBody, {
          'email': 'user@koel.test',
          'password': 'secret',
        });
      },
    );

    test(
      'returns a challenge and stores no token when 2FA is required',
      () async {
        client.willReturn(json: {'two_factor': true, 'login_token': 'lt-123'});

        final challenge = await auth.login(
          host: 'https://koel.test',
          email: 'user@koel.test',
          password: 'secret',
        );

        expect(challenge, isNotNull);
        expect(challenge!.loginToken, 'lt-123');
        expect(preferences.apiToken, isNull);
        expect(preferences.audioToken, isNull);
      },
    );
  });

  group('completeTwoFactorChallenge', () {
    test(
      'posts the login token and code, then stores the composite token',
      () async {
        client.willReturn(json: {'token': 'api-2fa', 'audio-token': 'aud-2fa'});

        await auth.completeTwoFactorChallenge(
          loginToken: 'lt-123',
          code: '123456',
        );

        expect(preferences.apiToken, 'api-2fa');
        expect(preferences.audioToken, 'aud-2fa');

        final request = client.requests.single;
        expect(request.url, 'https://koel.test/api/me/two-factor-challenge');
        expect(request.method, 'POST');
        expect(request.jsonBody, {'login_token': 'lt-123', 'code': '123456'});
      },
    );

    test('propagates a 401 for an invalid code', () async {
      client.willReturnRaw(status: 401, body: 'Invalid credentials');

      await expectLater(
        auth.completeTwoFactorChallenge(loginToken: 'lt-123', code: 'wrong'),
        throwsA(isA<HttpResponseException>()),
      );

      expect(preferences.apiToken, isNull);
    });
  });

  group('loginAnonymously', () {
    test(
      'posts the consent payload, stores the token and sets the user',
      () async {
        client.willReturn(
          json: {
            'token': 'anon-tok',
            'audio-token': 'anon-aud',
            'user': {
              'id': 7,
              'name': 'strange being',
              'is_anonymous': true,
              'role': 'user',
            },
          },
        );

        await auth.loginAnonymously(terms: true, privacy: true, locale: 'es');

        final request = client.requests.single;
        expect(request.url, 'https://koel.test/api/me/anonymous');
        expect(request.method, 'POST');
        expect(request.jsonBody, {
          'terms': true,
          'privacy': true,
          'locale': 'es',
        });
        expect(preferences.apiToken, 'anon-tok');
        expect(preferences.audioToken, 'anon-aud');
        expect(auth.isAnonymous, isTrue);
        expect(auth.authUser.name, 'strange being');
        expect(auth.authUser.role, 'user');
        expect(auth.authUser.canMutate, isFalse);
      },
    );

    test(
      'emits the login stream and reads the user from me when absent',
      () async {
        final loggedIn = <User>[];
        final subscription = AuthProvider.userLoggedInStream.listen(
          loggedIn.add,
        );
        addTearDown(subscription.cancel);

        client.willReturn(
          json: {'token': 'anon-tok', 'audio-token': 'anon-aud'},
        );
        await auth.loginAnonymously(terms: true, privacy: true, locale: 'en');
        await Future<void>.delayed(Duration.zero);

        expect(loggedIn, hasLength(1));
        expect(auth.isAnonymous, isFalse);
        expect(client.requests, hasLength(2));
        expect(client.requests.last.method, 'GET');
        expect(client.requests.last.url, 'https://koel.test/api/me');
      },
    );

    test('a 404 flag-off response throws and stores no token', () async {
      client.willReturnRaw(
        status: 404,
        body: jsonEncode({'message': 'Not found'}),
      );

      await expectLater(
        auth.loginAnonymously(terms: true, privacy: true, locale: 'en'),
        throwsA(isA<HttpResponseException>()),
      );

      expect(preferences.apiToken, isNull);
      expect(preferences.audioToken, isNull);
    });
  });

  group('Google sign-in', () {
    test(
      'posts the id token without a bearer and stores the composite token',
      () async {
        preferences.apiToken = 'stale-token';
        client.willReturn(json: {'token': 'g-tok', 'audio-token': 'g-aud'});

        final result = await auth.signInWithGoogle(idToken: 'x');

        expect(result, isA<GoogleSignInSuccess>());
        final request = client.requests.single;
        expect(request.url, 'https://koel.test/api/me/google');
        expect(request.method, 'POST');
        expect(request.jsonBody, {'id_token': 'x'});
        expect(request.headers.containsKey('authorization'), isFalse);
        expect(preferences.apiToken, 'g-tok');
        expect(preferences.audioToken, 'g-aud');
      },
    );

    test('returns the 2FA challenge and stores no token', () async {
      preferences.apiToken = null;
      client.willReturn(json: {'two_factor': true, 'login_token': 'lt-g'});

      final result = await auth.signInWithGoogle(idToken: 'x');

      expect(result, isA<GoogleSignInTwoFactor>());
      expect((result as GoogleSignInTwoFactor).challenge.loginToken, 'lt-g');
      expect(preferences.apiToken, isNull);
      expect(preferences.audioToken, isNull);
    });

    test('returns the consent data for a new identity', () async {
      preferences.apiToken = null;
      client.willReturn(
        json: {
          'requires_consent': true,
          'sso_user': {
            'provider': 'Google',
            'id': 'google-1',
            'email': 'user@example.com',
            'name': 'User',
            'avatar': 'https://example.com/avatar.png',
          },
          'legal_urls': {'terms_url': '/terms', 'privacy_url': '/privacy'},
        },
      );

      final result = await auth.signInWithGoogle(idToken: 'x');

      expect(result, isA<GoogleSignInConsentRequired>());
      final consent = result as GoogleSignInConsentRequired;
      expect(consent.idToken, 'x');
      expect(consent.ssoUser.provider, 'Google');
      expect(consent.ssoUser.id, 'google-1');
      expect(consent.ssoUser.email, 'user@example.com');
      expect(consent.ssoUser.name, 'User');
      expect(consent.ssoUser.avatar, 'https://example.com/avatar.png');
      expect(consent.legalUrls.termsUrl, '/terms');
      expect(consent.legalUrls.privacyUrl, '/privacy');
      expect(preferences.apiToken, isNull);
      expect(preferences.audioToken, isNull);
    });

    test('tolerates missing sso_user and legal_urls', () async {
      client.willReturn(json: {'requires_consent': true});

      final result = await auth.signInWithGoogle(idToken: 'x');

      final consent = result as GoogleSignInConsentRequired;
      expect(consent.ssoUser.provider, isNull);
      expect(consent.legalUrls.termsUrl, isNull);
      expect(consent.legalUrls.privacyUrl, isNull);
    });

    test(
      'sends only id_token, terms and privacy to the consent endpoint',
      () async {
        client.willReturn(json: {'token': 'g-tok', 'audio-token': 'g-aud'});

        final result = await auth.completeGoogleConsent(
          idToken: 'x',
          terms: true,
          privacy: true,
        );

        expect(result, isA<GoogleSignInSuccess>());
        final request = client.requests.single;
        expect(request.url, 'https://koel.test/api/me/google/consent');
        expect(request.method, 'POST');
        expect(request.jsonBody, {
          'id_token': 'x',
          'terms': true,
          'privacy': true,
        });
        expect(request.headers.containsKey('authorization'), isFalse);
        expect(preferences.apiToken, 'g-tok');
        expect(preferences.audioToken, 'g-aud');
      },
    );

    test('propagates email_unverified from login', () async {
      client.willReturnRaw(
        status: 401,
        body: jsonEncode({'message': 'Unverified', 'code': 'email_unverified'}),
      );

      await expectLater(
        auth.signInWithGoogle(idToken: 'x'),
        throwsA(isA<HttpResponseException>()),
      );
    });

    test('propagates consent_unavailable from the consent endpoint', () async {
      client.willReturnRaw(
        status: 422,
        body: jsonEncode({
          'message': 'Unavailable',
          'code': 'consent_unavailable',
        }),
      );

      await expectLater(
        auth.completeGoogleConsent(idToken: 'x', terms: true, privacy: true),
        throwsA(isA<HttpResponseException>()),
      );
    });

    test(
      'signOutGoogle signs out and clears the session without DELETE me',
      () async {
        final service = _FakeGoogleSignInService();
        auth.setGoogleSignInServiceForTesting(service);
        preferences.apiToken = 'tok';
        preferences.audioToken = 'aud';
        auth.setAuthUser(User(id: 1, name: 'User', email: 'user@example.com'));

        await auth.signOutGoogle();
        await Future<void>.delayed(Duration.zero);

        expect(service.signOutCalls, 1);
        expect(client.requests, isEmpty);
        expect(auth.maybeAuthUser, isNull);
        expect(preferences.apiToken, isNull);
        expect(preferences.audioToken, isNull);
      },
    );
  });

  group('expiry', () {
    test('a 401 anonymous_session_expired invokes the handler once', () async {
      var calls = 0;
      api.onAnonymousSessionExpired = () => calls++;

      client.willReturnRaw(
        status: 401,
        body: jsonEncode({'code': 'anonymous_session_expired'}),
      );

      await expectLater(api.get('me'), throwsA(isA<HttpResponseException>()));

      expect(calls, 1);
    });

    test('an ordinary 401 does not invoke the handler', () async {
      var calls = 0;
      api.onAnonymousSessionExpired = () => calls++;

      client.willReturnRaw(
        status: 401,
        body: jsonEncode({'message': 'Unauthenticated'}),
      );

      await expectLater(api.get('me'), throwsA(isA<HttpResponseException>()));

      expect(calls, 0);
    });

    test('clearSession never calls DELETE me and clears the tokens', () async {
      preferences.apiToken = 'tok';
      preferences.audioToken = 'aud';
      auth.setAuthUser(User(id: 1, name: 'strange being', email: ''));

      auth.clearSession();
      await Future<void>.delayed(Duration.zero);

      expect(auth.maybeAuthUser, isNull);
      expect(preferences.apiToken, isNull);
      expect(preferences.audioToken, isNull);
      expect(client.requests, isEmpty);
    });
  });
}

class _FakeGoogleSignInService extends GoogleSignInService {
  _FakeGoogleSignInService() : super(clientId: 'fake');

  int signOutCalls = 0;

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }
}
