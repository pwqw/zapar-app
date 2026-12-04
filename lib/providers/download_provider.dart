import 'dart:async';

import 'package:app/mixins/stream_subscriber.dart';
import 'package:app/models/models.dart';
import 'package:app/providers/providers.dart';
import 'package:app/services/download_storage.dart';
import 'package:app/services/log_service.dart';
import 'package:app/utils/crypto.dart';
import 'package:app/utils/platform_compat.dart' as platform;
import 'package:app/utils/preferences.dart' as preferences;
import 'package:collection/collection.dart';
import 'package:get_storage/get_storage.dart';

class Download {
  final Playable playable;
  final String path;

  Download({required this.playable, required this.path});
}

class DownloadProvider with StreamSubscriber {
  final PlayableProvider _playableProvider;
  final bool Function()? _allowsDownload;
  final bool Function()? _isAnonymousSession;
  final _downloads = <Download>[];

  List<Playable> get playables => _downloads.map((d) => d.playable).toList();

  final _downloadsCleared = StreamController<bool>.broadcast();
  final _downloadRemoved = StreamController<Playable>.broadcast();
  final _playableDownloaded = StreamController<Download>.broadcast();

  Stream<bool> get downloadsClearedStream => _downloadsCleared.stream;

  Stream<Playable> get downloadRemovedStream => _downloadRemoved.stream;

  Stream<Download> get playableDownloadedStream => _playableDownloaded.stream;

  static const serializedPlayableContainer = 'Downloads';
  static final _playableStorage = GetStorage(serializedPlayableContainer);

  DownloadProvider({
    required PlayableProvider playableProvider,
    bool Function()? allowsDownload,
    bool Function()? isAnonymousSession,
  }) : _playableProvider = playableProvider,
       _allowsDownload = allowsDownload,
       _isAnonymousSession = isAnonymousSession {
    subscribe(
      AuthProvider.userLoggedOutStream.listen((_) {
        _downloads.clear();
      }),
    );

    subscribe(
      AuthProvider.userLoggedInStream.listen((_) {
        // re-collect downloads when the user logs in (e.g., when there's a user
        // switch)
        _collectDownloads();
      }),
    );

    _collectDownloads();
  }

  bool get supportsDownloads => platform.supportsDownloads;

  Future<String> get downloadsDir async {
    final hash = sha256(
      '${preferences.host}${preferences.userEmail}'.toLowerCase(),
    );

    return downloadsDirectory(hash);
  }

  Future<void> _collectDownloads() async {
    _downloads.clear();
    final serializedPlayables =
        _playableStorage.read<List<dynamic>>(serializedPlayableKey) ?? [];

    if (supportsDownloads) {
      final directory = await downloadsDir;

      serializedPlayables.forEach((json) {
        var playable = Playable.fromJson(json);
        final path = findDownloadPath(directory, playable.cacheKey);

        if (path != null && !_downloads.any((d) => d.playable == playable)) {
          _downloads.add(Download(playable: playable, path: path));
        }
      });
    }

    _playableProvider.syncWithVault(this.playables);
  }

  get serializedPlayableKey =>
      '${preferences.host}.${preferences.userEmail}.songs';

  Future<void> download({required Playable playable}) async {
    if (!supportsDownloads) return;

    if (_allowsDownload?.call() == false) {
      LogService.instance.warning(
        'Download skipped: the server does not allow downloads.',
      );
      return;
    }

    if (_isAnonymousSession?.call() == true) {
      LogService.instance.warning(
        'Download skipped: anonymous sessions cannot download.',
      );
      return;
    }

    final directory = await downloadsDir;
    final String path;

    try {
      path = await saveDownload(
        playable.sourceUrl,
        directory,
        playable.cacheKey,
      );
    } catch (error, stackTrace) {
      LogService.instance.error(
        'Download failed for ${playable.id}.',
        error: error,
        stackTrace: stackTrace,
      );

      return;
    }

    final download = Download(playable: playable, path: path);
    _playableStorage.write(
      serializedPlayableKey,
      playables
        ..add(playable)
        ..toSet()
        ..toList(),
    );

    _playableDownloaded.add(download);
    _downloads.add(download);
  }

  Download? getForPlayable(Playable playable) {
    return _downloads.firstWhereOrNull((d) => d.playable == playable);
  }

  bool has({required Playable playable}) => getForPlayable(playable) != null;

  void persistMetadata() {
    _playableStorage.write(serializedPlayableKey, playables);
  }

  void persistMetadataIfNeeded(Playable playable) {
    if (has(playable: playable)) persistMetadata();
  }

  Future<void> removeForPlayable(Playable playable) async {
    _removePlayable(playable);
    _downloadRemoved.add(playable);

    _downloads.removeWhere((element) => element.playable.id == playable.id);
    _playableStorage.write(serializedPlayableKey, playables..remove(playable));
  }

  Future<void> clear() async {
    await Future.forEach<Playable>(playables, (playable) async {
      await _removePlayable(playable);
    });

    _downloadsCleared.add(true);
    _downloads.clear();
    _playableStorage.remove(serializedPlayableKey);
  }

  Future<void> _removePlayable(Playable playable) async {
    var download = getForPlayable(playable);

    if (download == null) return;

    await deleteDownloadFile(download.path);
  }
}
