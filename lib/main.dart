import 'package:app/app_providers.dart';
import 'package:app/audio_bootstrap.dart';
import 'package:app/audio_handler.dart';
import 'package:app/providers/providers.dart';
import 'package:app/router.dart';
import 'package:app/services/log_service.dart';
import 'package:app/ui/app.dart';
import 'package:app/ui/screens/screens.dart';
import 'package:app/utils/api_request.dart' as api;
import 'package:app/utils/quick_actions.dart';
import 'package:app/utils/route_state.dart';
import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:provider/provider.dart';

late KoelAudioHandler audioHandler;
final quickActions = KoelQuickActions();

Future<void> main() async {
  api.apiLogSink = (
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    LogService.instance.error(message, error: error, stackTrace: stackTrace);
  };

  audioHandler = await initAudioHandler();

  await GetStorage.init('Preferences');
  await GetStorage.init(DownloadProvider.serializedPlayableContainer);

  // Register early so a cold launch via a shortcut is captured and buffered
  // until the main screen is ready to act on it.
  quickActions.initialize();

  final consentProvider = ConsentProvider();
  api.onConsentRequired = () {
    if (!consentProvider.showGate()) return;

    final navigator = AppRouter.navigatorKey.currentState;
    if (navigator == null) {
      consentProvider.hideGate();
      return;
    }

    navigator.pushNamed(ConsentScreen.routeName);
  };

  final authProvider = AuthProvider();
  final localeProvider = LocaleProvider();
  await localeProvider.load();

  // One return to login per expiry. Reset when a new session starts so a
  // later anonymous session can expire once more.
  var anonymousExpiryHandled = false;
  AuthProvider.userLoggedInStream.listen((_) => anonymousExpiryHandled = false);

  api.onAnonymousSessionExpired = () async {
    if (anonymousExpiryHandled) return;
    anonymousExpiryHandled = true;

    // The server already invalidated the session: never send `DELETE me`
    // here, or the same 401 would loop back into this handler.
    authProvider.clearSession();
    RouteState.clear();
    try {
      await audioHandler.cleanUpUponLogout();
    } catch (_) {
      // Audio cleanup is best effort; returning to login still wins.
    }

    AppRouter.navigatorKey.currentState?.pushNamedAndRemoveUntil(
      LoginScreen.routeName,
      (_) => false,
      arguments: LoginScreen.expiredSessionArgument,
    );
  };

  runApp(
    MultiProvider(
      providers: buildKoelSingleChildProviders(
        authProvider: authProvider,
        consentProvider: consentProvider,
        localeProvider: localeProvider,
      ),
      child: const App(),
    ),
  );
}
