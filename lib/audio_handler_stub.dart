import 'dart:async';

import 'package:app/models/models.dart';
import 'package:app/providers/download_provider.dart';
import 'package:app/providers/playable_provider.dart';
import 'package:app/utils/preferences.dart' as preferences;
import 'package:audio_service/audio_service.dart';

/// Minimal stand-in for the just_audio player exposed by the native handler.
/// The widgets only rely on a position stream and seeking.
class StubAudioPlayer {
  final _positionController = StreamController<Duration>.broadcast();

  Stream<Duration> get positionStream => _positionController.stream;

  Duration get position => Duration.zero;

  Future<void> seek(Duration position) async {}
}

/// Web implementation of the audio handler. There is no real playback in the
/// browser, but the queue and playback state stay usable by the rest of the UI.
class KoelAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  final _player = StubAudioPlayer();

  StubAudioPlayer get player => _player;

  AudioServiceRepeatMode repeatMode = AudioServiceRepeatMode.none;

  var _isRadioMode = false;

  bool get isRadioMode => _isRadioMode;

  int get currentQueueIndex {
    final current = mediaItem.value;
    if (current == null) return -1;

    return queue.value.indexOf(current);
  }

  Future<void> init({
    required PlayableProvider playableProvider,
    required DownloadProvider downloadProvider,
  }) async {
    repeatMode = preferences.repeatMode;
  }

  void enterRadioMode(Object radioPlayer) {
    _isRadioMode = true;
  }

  void exitRadioMode() {
    _isRadioMode = false;
  }

  void updateRadioPlaybackState({
    required bool playing,
    required AudioProcessingState processingState,
  }) {
    playbackState.add(
      PlaybackState(
        controls: [if (playing) MediaControl.pause else MediaControl.play],
        processingState: processingState,
        playing: playing,
      ),
    );
  }

  @override
  Future<void> play() async {
    playbackState.add(playbackState.value.copyWith(playing: true));
  }

  @override
  Future<void> pause() async {
    playbackState.add(playbackState.value.copyWith(playing: false));
  }

  @override
  Future<void> stop() async {
    playbackState.add(PlaybackState());
  }

  Future<void> queueAndPlay(Playable playable) async {
    await queueAfterCurrent(playable);
    await _playAtIndex(queue.value.indexOf(await playable.asMediaItem()));
  }

  Future<void> maybeQueueAndPlay(Playable playable, {position = 0}) async {
    if (await queued(playable)) {
      await _playAtIndex(queue.value.indexOf(await playable.asMediaItem()));
    } else {
      await queueAndPlay(playable);
    }
  }

  Future<void> queueAfterCurrent(Playable playable) async {
    final mediaItem = await playable.asMediaItem();

    if (await queued(playable)) {
      await removeQueueItem(mediaItem);
    }

    await insertQueueItem(currentQueueIndex + 1, mediaItem);
  }

  Future<void> playOrPause() async {
    if (playbackState.value.playing) {
      await pause();
    } else {
      await play();
    }
  }

  @override
  Future<void> skipToNext() async {
    if (currentQueueIndex == -1) return;

    var nextIndex = currentQueueIndex + 1;

    if (nextIndex >= queue.value.length) {
      if (repeatMode == AudioServiceRepeatMode.all) {
        nextIndex = 0;
      } else {
        return;
      }
    }

    await _playAtIndex(nextIndex);
  }

  Future<void> _playAtIndex(int index) async {
    if (index < 0 || index >= queue.value.length) return;

    final item = queue.value[index];
    mediaItem.add(item);
    playbackState.add(
      playbackState.value.copyWith(
        playing: true,
        processingState: AudioProcessingState.ready,
        queueIndex: index,
      ),
    );
  }

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> skipToPrevious() async {
    if (currentQueueIndex == -1) return;

    var previousIndex = currentQueueIndex - 1;

    if (previousIndex < 0) {
      if (repeatMode == AudioServiceRepeatMode.all) {
        previousIndex = queue.value.length - 1;
      } else {
        return;
      }
    }

    await _playAtIndex(previousIndex);
  }

  Future<bool> queued(Playable playable) async =>
      queue.value.contains(await playable.asMediaItem());

  @override
  Future<void> removeQueueItemAt(int index) async {
    if (index == currentQueueIndex) await skipToNext();

    if (index >= queue.value.length) return;

    queue.value.removeAt(index);
    queue.add(queue.value);
  }

  void moveQueueItem(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) newIndex -= 1;

    final item = queue.value.removeAt(oldIndex);
    queue.value.insert(newIndex, item);
    queue.add(queue.value);
  }

  Future<void> clearQueue() async {
    await updateQueue([]);
  }

  Future<void> setVolume(double value) async {}

  Future<void> replaceQueue(
    List<Playable> playables, {
    bool shuffle = false,
    bool autoPlay = true,
  }) async {
    final items = await Future.wait(playables.map((p) => p.asMediaItem()));
    if (shuffle) items.shuffle();

    await updateQueue(items);

    if (autoPlay) {
      await _playAtIndex(0);
    }
  }

  Future<AudioServiceRepeatMode> rotateRepeatMode() async {
    switch (repeatMode) {
      case AudioServiceRepeatMode.none:
        repeatMode = AudioServiceRepeatMode.all;
        break;
      case AudioServiceRepeatMode.all:
        repeatMode = AudioServiceRepeatMode.one;
        break;
      default:
        repeatMode = AudioServiceRepeatMode.none;
        break;
    }

    preferences.repeatMode = repeatMode;
    await setRepeatMode(repeatMode);

    return repeatMode;
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    this.repeatMode = repeatMode;
    playbackState.add(playbackState.value.copyWith(repeatMode: repeatMode));
  }

  Future<void> cleanUpUponLogout() async {
    await stop();
    await clearQueue();
  }

  Future<void> queueToBottom(Playable playable) async {
    final mediaItem = await playable.asMediaItem();

    if (await queued(playable)) {
      await removeQueueItem(mediaItem);
    }

    await addQueueItem(mediaItem);
  }

  Future<void> removeFromQueue(Playable playable) async {
    if (await queued(playable)) {
      await removeQueueItem(await playable.asMediaItem());
    }
  }

  num? getPlaybackPositionFromState(String playableId) => null;

  void setPlaybackPositionToState(String playableId, num position) {}
}
