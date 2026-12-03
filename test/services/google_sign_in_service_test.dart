import 'package:app/services/google_sign_in_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  group('isConfigured', () {
    test('is false without a server client id', () {
      expect(GoogleSignInService(clientId: '').isConfigured, isFalse);
    });

    test('is true with a server client id', () {
      expect(GoogleSignInService(clientId: 'server-id').isConfigured, isTrue);
    });
  });

  group('isSupported', () {
    test('is true on Android', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      expect(GoogleSignInService(clientId: 'server-id').isSupported, isTrue);
    });

    test('is false outside Android', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      expect(GoogleSignInService(clientId: 'server-id').isSupported, isFalse);
    });
  });
}
