import 'package:app/models/song.dart';
import 'package:app/providers/download_provider.dart';
import 'package:app/providers/playable_provider.dart';
import 'package:app/services/log_service.dart';
import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';

import '../helpers/api_test_setup.dart';

void main() {
  setUpAll(() async {
    await initApiTestEnvironment();
    await GetStorage.init(DownloadProvider.serializedPlayableContainer);
  });
  setUp(() {
    setUpApiTest();
    LogService.instance.resetForTesting();
  });
  tearDown(tearDownApiTest);

  DownloadProvider buildProvider({
    bool allowsDownload = true,
    bool anonymous = false,
  }) => DownloadProvider(
    playableProvider: PlayableProvider(),
    allowsDownload: () => allowsDownload,
    isAnonymousSession: () => anonymous,
  );

  test('does not download when the installation disables downloads', () async {
    final provider = buildProvider(allowsDownload: false);
    final song = Song.fake();

    await provider.download(playable: song);

    expect(provider.has(playable: song), isFalse);
    expect(
      LogService.instance.entries.single.message,
      contains('does not allow downloads'),
    );
  });

  test('does not download for an anonymous session', () async {
    final provider = buildProvider(allowsDownload: true, anonymous: true);
    final song = Song.fake();

    await provider.download(playable: song);

    expect(provider.has(playable: song), isFalse);
    expect(
      LogService.instance.entries.single.message,
      contains('anonymous sessions'),
    );
  });

  test('records nothing when the transfer fails', () async {
    preferences.host = 'http://127.0.0.1:1';
    final provider = buildProvider();
    final song = Song.fake();

    await provider.download(playable: song);

    expect(provider.has(playable: song), isFalse);
    expect(provider.playables, isEmpty);
    expect(
      LogService.instance.entries.single.message,
      contains('Download failed for ${song.id}'),
    );
  });
}
