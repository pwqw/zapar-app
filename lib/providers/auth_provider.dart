import 'dart:async';

import 'package:app/app_state.dart';
import 'package:app/constants/constants.dart';
import 'package:app/mixins/stream_subscriber.dart';
import 'package:app/models/models.dart';
import 'package:app/utils/api_request.dart';
import 'package:app/utils/preferences.dart' as preferences;

class AuthProvider with StreamSubscriber {
  User? _authUser;

  User get authUser => _authUser!;

  User? get maybeAuthUser => _authUser;

  bool get isAnonymous => _authUser?.isAnonymous ?? false;

  static final _userLoggedIn = StreamController<User>.broadcast();
  static final userLoggedInStream = _userLoggedIn.stream;

  static final _userLoggedOut = StreamController<void>.broadcast();
  static final userLoggedOutStream = _userLoggedOut.stream;

  AuthProvider() {
    subscribe(userLoggedOutStream.listen((_) {
      preferences.apiToken = null;
      preferences.audioToken = null;
      AppState.clear();
    }));
  }

  /// Returns a [TwoFactorChallenge] when the server requires a second factor,
  /// or `null` when the credentials alone completed the login.
  Future<TwoFactorChallenge?> login(
      {required String host,
      required String email,
      required String password}) async {
    preferences.host = host;

    final loginData = <String, String>{
      'email': email,
      'password': password,
    };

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
    final response = await post('me/two-factor-challenge', data: {
      'login_token': loginToken,
      'code': code,
    });

    _storeCompositeToken(response);
  }

  Future<void> loginWithOneTimeToken({
    required String host,
    required String token,
  }) async {
    preferences.host = host;

    final loginData = <String, String>{
      'token': token,
    };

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

    final response = await post('me/anonymous', data: {
      'terms': terms,
      'privacy': privacy,
      'locale': locale,
    });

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
