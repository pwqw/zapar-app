import 'package:app/app_providers.dart';
import 'package:app/audio_bootstrap.dart';
import 'package:app/audio_handler.dart';
import 'package:app/providers/providers.dart';
import 'package:app/services/log_service.dart';
import 'package:app/ui/app.dart';
import 'package:app/utils/api_request.dart';
import 'package:app/utils/quick_actions.dart';
import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:provider/provider.dart';

late KoelAudioHandler audioHandler;
final quickActions = KoelQuickActions();

Future<void> main() async {
  apiLogSink = (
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

  runApp(
    MultiProvider(
      providers: buildKoelSingleChildProviders(),
      child: const App(),
    ),
  );
}
