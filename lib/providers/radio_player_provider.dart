import 'dart:async';

import 'package:app/exceptions/exceptions.dart';
import 'package:app/main.dart';
import 'package:app/models/models.dart';
import 'package:app/services/icy_relay.dart';
import 'package:app/services/log_service.dart';
import 'package:app/utils/api_request.dart' as api;
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

class RadioPlayerProvider with ChangeNotifier {
  /// The server caches now-playing for 15 seconds and probes ICY on the first
  /// request, so polling faster only returns the same payload.
  static const nowPlayingPollInterval = Duration(seconds: 15);

  final _player = AudioPlayer();
  final _relay = IcyRelay();
  RadioStation? _currentStation;
  var _playing = false;
  var _loading = false;
  String? _streamTitle;
  Timer? _nowPlayingTimer;
  var _nowPlayingFailureLogged = false;

  StreamSubscription? _playingSubscription;
  StreamSubscription? _processingSubscription;
  StreamSubscription? _queuePlaybackSubscription;

  RadioStation? get currentStation => _currentStation;
  bool get playing => _playing;
  bool get loading => _loading;
  bool get active => _currentStation != null;
  String? get streamTitle => _streamTitle;

  RadioPlayerProvider() {
    _playingSubscription = _player.playingStream.listen((playing) {
      _playing = playing;
      if (active && audioHandler.isRadioMode) {
        audioHandler.updateRadioPlaybackState(
          playing: playing,
          processingState: _loading
              ? AudioProcessingState.buffering
              : AudioProcessingState.ready,
        );
      }
      notifyListeners();
    });

    _processingSubscription = _player.processingStateStream.listen((state) {
      _loading =
          state == ProcessingState.loading ||
          state == ProcessingState.buffering;
      if (active && audioHandler.isRadioMode) {
        audioHandler.updateRadioPlaybackState(
          playing: _playing,
          processingState: const {
            ProcessingState.idle: AudioProcessingState.idle,
            ProcessingState.loading: AudioProcessingState.loading,
            ProcessingState.buffering: AudioProcessingState.buffering,
            ProcessingState.ready: AudioProcessingState.ready,
            ProcessingState.completed: AudioProcessingState.completed,
          }[state]!,
        );
      }
      notifyListeners();
    });

    // When queue playback starts, stop radio
    _queuePlaybackSubscription = audioHandler.playbackState.listen((state) {
      if (state.playing && active && !audioHandler.isRadioMode) {
        stop();
      }
    });
  }

  /// Whether [url] is an absolute `http(s)` stream the player can open.
  static bool isPlayableUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  /// Returns the station's direct stream URL. Radio is played from its own
  /// host: there is no audio proxy and no token in the URL.
  static String resolveStreamUrl(RadioStation station) {
    if (!isPlayableUrl(station.url)) {
      throw const RadioStreamException();
    }

    return station.url;
  }

  /// Returns the URL the player should open: the station URL itself for `https`
  /// streams, or a loopback relay URL for plain `http` ones. Falls back to the
  /// direct URL when the relay cannot start.
  Future<String> resolvePlaybackUrl(RadioStation station) async {
    final url = resolveStreamUrl(station);
    if (Uri.parse(url).scheme != 'http') return url;

    final relayUrl = await _relay.start(Uri.parse(url));
    return relayUrl?.toString() ?? url;
  }

  /// Parses a `GET /api/radio/stations/{id}/now-playing` payload. A missing,
  /// null or blank `stream_title` means "no title" and clears the previous one.
  static String? streamTitleFromResponse(Object? response) {
    if (response is! Map) return null;

    final title = response['stream_title'];
    if (title is! String) return null;

    final trimmed = title.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static MediaItem mediaItemForStation(
    RadioStation station, {
    String? streamTitle,
  }) {
    return MediaItem(
      id: 'radio-${station.id}',
      title: streamTitle ?? station.name,
      artist: streamTitle != null ? station.name : 'Radio',
      artUri: station.logo != null ? Uri.tryParse(station.logo!) : null,
    );
  }

  Future<void> play(RadioStation station) async {
    // Resolve before touching the queue or the radio state so an unusable URL
    // leaves both exactly as they were.
    final streamUrl = await resolvePlaybackUrl(station);

    // Drop the previous station's poll so a failed start does not leave a
    // timer fetching metadata for a station that is no longer on air.
    _stopNowPlayingPolling();

    // Pause the main queue player before entering radio mode
    if (audioHandler.playbackState.value.playing) {
      await audioHandler.pause();
    }

    audioHandler.enterRadioMode(_player);

    _currentStation = station;
    _streamTitle = null;
    _loading = true;
    notifyListeners();

    // Push radio station info to the OS media session
    audioHandler.mediaItem.add(mediaItemForStation(station));

    try {
      await _player.setUrl(streamUrl);
      await _player.play();
      // Delay the first poll briefly to let the playing state propagate
      // so the UI is ready to display the stream title.
      Future.delayed(const Duration(seconds: 2), () {
        if (active && _currentStation?.id == station.id) {
          _startNowPlayingPolling(station);
        }
      });
    } catch (_) {
      _currentStation = null;
      _loading = false;
      audioHandler.exitRadioMode();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> stop() async {
    _stopNowPlayingPolling();
    await _player.stop();
    await _relay.stop();
    _currentStation = null;
    _playing = false;
    _loading = false;
    _streamTitle = null;
    audioHandler.exitRadioMode();
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    if (_playing) {
      await _player.pause();
    } else if (_currentStation != null) {
      await _player.play();
    }
  }

  /// Re-emit the OS media-session metadata for the current station.
  /// Use after editing the station's name or logo so the lock-screen /
  /// notification controls pick up the new values without restarting
  /// the stream.
  void refreshMediaItem() {
    final station = _currentStation;
    if (station == null) return;

    audioHandler.mediaItem.add(
      mediaItemForStation(station, streamTitle: _streamTitle),
    );
  }

  void _startNowPlayingPolling(RadioStation station) {
    _stopNowPlayingPolling();
    _nowPlayingFailureLogged = false;
    _fetchNowPlaying(station);
    _nowPlayingTimer = Timer.periodic(nowPlayingPollInterval, (_) {
      _fetchNowPlaying(station);
    });
  }

  void _stopNowPlayingPolling() {
    _nowPlayingTimer?.cancel();
    _nowPlayingTimer = null;
  }

  Future<void> _fetchNowPlaying(RadioStation station) async {
    try {
      final response = await api.get(
        'radio/stations/${station.id}/now-playing',
      );

      _nowPlayingFailureLogged = false;

      if (!active || _currentStation?.id != station.id) return;

      final title = streamTitleFromResponse(response);
      if (title != _streamTitle) {
        _streamTitle = title;
        audioHandler.mediaItem.add(
          mediaItemForStation(station, streamTitle: title),
        );
        notifyListeners();
      }
    } catch (_) {
      // A missing or failed now-playing lookup never stops the stream. Log
      // once per failure streak so a flaky network doesn't flood the log.
      if (_nowPlayingFailureLogged) return;
      _nowPlayingFailureLogged = true;
      LogService.instance.debug(
        'Now-playing metadata is unavailable; keeping the current title.',
      );
    }
  }

  @override
  void dispose() {
    _stopNowPlayingPolling();
    unawaited(_relay.stop());
    _playingSubscription?.cancel();
    _processingSubscription?.cancel();
    _queuePlaybackSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }
}
