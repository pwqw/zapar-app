import 'package:app/audio_handler.dart';
import 'package:audio_service/audio_service.dart';

Future<KoelAudioHandler> initAudioHandler() {
  return AudioService.init(
    builder: () => KoelAudioHandler(),
    config: AudioServiceConfig(
      androidNotificationChannelId: 'ar.zap.app.channel.audio',
      androidNotificationChannelName: 'Zapar audio playback',
      androidNotificationOngoing: true,
    ),
  );
}
