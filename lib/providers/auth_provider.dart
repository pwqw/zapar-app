import 'dart:async';

import 'package:app/app_state.dart';
import 'package:app/constants/constants.dart';
import 'package:app/mixins/stream_subscriber.dart';
import 'package:app/models/models.dart';
import 'package:app/services/google_sign_in_service.dart';
import 'package:app/utils/api_request.dart';
import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter/foundation.dart';

class AuthProvider with StreamSubscriber {
  GoogleSignInService _googleSignInService;

  AuthProvider({GoogleSignInService? googleSignInService})
      : _googleSignInService = googleSignInService ?? GoogleSignInService() {
    subscribe(
      userLoggedOutStream.listen((_) {
        preferences.apiToken = null;
        preferences.audioToken = null;
        AppState.clear();
      }),
    );
  }

  GoogleSignInService get googleSignInService => _googleSignInService;

  @visibleForTesting
  void setGoogleSignInServiceForTesting(GoogleSignInService service) =>
      _googleSignInService = service;

  User? _authUser;

  User get authUser => _authUser!;

  User? get maybeAuthUser => _authUser;

  bool get isAnonymous => _authUser?.isAnonymous ?? false;

  static final _userLoggedIn = StreamController<User>.broadcast();
  static final userLoggedInStream = _userLoggedIn.stream;

  static final _userLoggedOut = StreamController<void>.broadcast();
  static final userLoggedOutStream = _userLoggedOut.stream;

  /// Returns a [TwoFactorChallenge] when the server requires a second factor,
  /// or `null` when the credentials alone completed the login.
  Future<TwoFactorChallenge?> login({
    required String host,
    required String email,
    required String password,
  }) async {
    preferences.host = host;

    final loginData = <String, String>{'email': email, 'password': password};

    final response = await post('me', data: loginData);

    if (response['two_factor'] == true) {
      return TwoFactorChallenge(loginToken: response['login_token']);
    }

    _storeCompositeToken(response);
    return null;
  }

  Future<void> completeTwoFactorChallenge({
    required String loginToken,
    required String code,
  }) async {
    final response = await post(
      'me/two-factor-challenge',
      data: {'login_token': loginToken, 'code': code},
    );

    _storeCompositeToken(response);
  }

  Future<void> loginWithOneTimeToken({
    required String host,
    required String token,
  }) async {
    preferences.host = host;

    final loginData = <String, String>{'token': token};

    _storeCompositeToken(await post('me/otp', data: loginData));
  }

  /// Creates an account-less session. The server owns the localized display
  /// name; a missing `user` in the response falls back to a single `GET me`.
  Future<void> loginAnonymously({
    required bool terms,
    required bool privacy,
    required String locale,
  }) async {
    if (preferences.storage.read('hostUrl') == null) {
      preferences.host = AppStrings.defaultHost;
    }

    final response = await post(
      'me/anonymous',
      data: {'terms': terms, 'privacy': privacy, 'locale': locale},
    );

    _storeCompositeToken(response);

    final rawUser = response is Map ? response['user'] : null;
    if (rawUser is Map) {
      final user = User.fromJson(Map<String, dynamic>.from(rawUser));
      _authUser = user;
      _userLoggedIn.add(user);
      return;
    }

    await tryGetAuthUser();
  }

  /// Posts the ID token from Google. The endpoint is public, so the request
  /// never carries a stale bearer. The caller reads the profile exactly once.
  Future<GoogleSignInResult> signInWithGoogle({required String idToken}) async {
    final response = await post(
      'me/google',
      data: {'id_token': idToken},
      authenticated: false,
    );

    return _handleGoogleResponse(response, idToken);
  }

  Future<GoogleSignInResult> completeGoogleConsent({
    required String idToken,
    required bool terms,
    required bool privacy,
  }) async {
    final response = await post(
      'me/google/consent',
      data: {'id_token': idToken, 'terms': terms, 'privacy': privacy},
      authenticated: false,
    );

    return _handleGoogleResponse(response, idToken);
  }

  GoogleSignInResult _handleGoogleResponse(Object? response, String idToken) {
    final data = response is Map
        ? Map<String, dynamic>.from(response)
        : const <String, dynamic>{};

    if (data['two_factor'] == true) {
      return GoogleSignInTwoFactor(
        challenge: TwoFactorChallenge(loginToken: data['login_token']),
      );
    }

    if (data['requires_consent'] == true) {
      return GoogleSignInConsentRequired(
        idToken: idToken,
        ssoUser: SsoUser.fromJson(data['sso_user']),
        legalUrls: LegalUrls.fromJson(data['legal_urls']),
      );
    }

    _storeCompositeToken(data);
    return const GoogleSignInSuccess(requiresProfileFetch: true);
  }

  Future<void> signOutGoogle() async {
    try {
      await _googleSignInService.signOut();
    } catch (_) {}

    clearSession();
  }

  void _storeCompositeToken(dynamic response) {
    preferences.apiToken = response['token'];
    preferences.audioToken = response['audio-token'];
  }

  void setAuthUser(User user) => _authUser = user;

  Future<User?> tryGetAuthUser() async {
    if (preferences.apiToken == null) {
      return null;
    }

    var user = User.fromJson(await get('me'));

    this.setAuthUser(user);
    _userLoggedIn.add(user);

    return authUser;
  }

  Future<void> logout() async {
    try {
      await delete('me');
    } catch (_) {}

    clearSession();
  }

  /// Drops the local session without calling `DELETE me`. Used when the server
  /// already invalidated the session, so the request would only fail again.
  void clearSession() {
    _authUser = null;
    _userLoggedOut.add(null);
  }
}

class TwoFactorChallenge {
  final String loginToken;

  const TwoFactorChallenge({required this.loginToken});
}

sealed class GoogleSignInResult {
  const GoogleSignInResult();
}

class GoogleSignInSuccess extends GoogleSignInResult {
  final bool requiresProfileFetch;

  const GoogleSignInSuccess({required this.requiresProfileFetch});
}

class GoogleSignInTwoFactor extends GoogleSignInResult {
  final TwoFactorChallenge challenge;

  const GoogleSignInTwoFactor({required this.challenge});
}

class GoogleSignInConsentRequired extends GoogleSignInResult {
  final String idToken;
  final SsoUser ssoUser;
  final LegalUrls legalUrls;

  const GoogleSignInConsentRequired({
    required this.idToken,
    required this.ssoUser,
    required this.legalUrls,
  });
}
