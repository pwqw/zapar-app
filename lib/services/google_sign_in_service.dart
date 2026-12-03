import 'package:app/services/log_service.dart';
import 'package:app/utils/platform_compat.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Thin seam over `google_sign_in` 7.x. Tests replace it with a fake so the
/// plugin is never initialized in a widget or provider test.
class GoogleSignInService {
  GoogleSignInService({
    String clientId = const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'),
    GoogleSignIn? googleSignIn,
  })  : _clientId = clientId,
        _googleSignInOverride = googleSignIn;

  final String _clientId;
  final GoogleSignIn? _googleSignInOverride;
  Future<void>? _initialization;

  GoogleSignIn get _googleSignIn =>
      _googleSignInOverride ?? GoogleSignIn.instance;

  bool get isConfigured => _clientId.trim().isNotEmpty;

  bool get isSupported => isAndroidPlatform;

  Future<String?> getIdToken() async {
    if (!isConfigured || !isSupported) return null;

    try {
      await _initialize();
      final account = await _googleSignIn.authenticate();
      return account.authentication.idToken;
    } on GoogleSignInException catch (error) {
      if (error.code != GoogleSignInExceptionCode.canceled) {
        LogService.instance.warning(
          'Google sign-in failed',
          error: error.code.name,
        );
      }
      return null;
    } catch (error, stackTrace) {
      LogService.instance.error(
        'Google sign-in failed',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<void> signOut() async {
    if (!isConfigured || !isSupported) return;

    try {
      await _initialize();
      await _googleSignIn.signOut();
    } catch (error, stackTrace) {
      LogService.instance.warning(
        'Google sign-out failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _initialize() =>
      _initialization ??= _googleSignIn.initialize(serverClientId: _clientId);
}
