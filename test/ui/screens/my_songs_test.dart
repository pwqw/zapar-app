import 'package:app/audio_handler.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/main.dart' as app;
import 'package:app/models/models.dart';
import 'package:app/providers/auth_provider.dart';
import 'package:app/providers/data_provider.dart';
import 'package:app/providers/download_provider.dart';
import 'package:app/providers/my_songs_provider.dart';
import 'package:app/providers/playable_provider.dart';
import 'package:app/providers/playlist_folder_provider.dart';
import 'package:app/providers/playlist_provider.dart';
import 'package:app/ui/screens/my_songs.dart';
import 'package:app/ui/widgets/spinner.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:rxdart/rxdart.dart';

import '../../helpers/api_test_setup.dart';

class _FakeAudioHandler extends Mock implements KoelAudioHandler {
  final _playbackState = BehaviorSubject.seeded(PlaybackState());
  final _mediaItem = BehaviorSubject<MediaItem?>.seeded(null);

  @override
  ValueStream<PlaybackState> get playbackState => _playbackState;

  @override
  ValueStream<MediaItem?> get mediaItem => _mediaItem;
}

class _FakeDownloadProvider extends Mock implements DownloadProvider {
  @override
  Stream<bool> get downloadsClearedStream => const Stream.empty();

  @override
  Stream<Playable> get downloadRemovedStream => const Stream.empty();

  @override
  Stream<Download> get playableDownloadedStream => const Stream.empty();

  @override
  bool has({required Playable playable}) => false;
}

class FakeMySongsProvider extends MySongsProvider {
  var loadCalls = 0;
  var queueCalls = 0;
  var queueResult = <Song>[];

  @override
  Future<void> load() async {
    loadCalls++;
  }

  @override
  Future<void> loadMore() async {}

  @override
  Future<List<Song>> queue({
    String sort = MySongsProvider.defaultSort,
    String order = MySongsProvider.defaultOrder,
    int limit = 500,
  }) async {
    queueCalls++;

    return queueResult;
  }
}

void main() {
  late FakeMySongsProvider provider;
  late AuthProvider auth;

  User user({bool canManageSongs = true, bool anonymous = false}) => User(
        id: 'user-1',
        name: 'Artist',
        email: 'artist@zap.ar',
        abilities: canManageSongs ? ['manage songs'] : const [],
        isAnonymous: anonymous,
      );

  setUpAll(() async => await initApiTestEnvironment());

  setUp(() {
    setUpApiTest();
    final audioHandler = _FakeAudioHandler();
    app.audioHandler = audioHandler;

    provider = FakeMySongsProvider();
    auth = AuthProvider()..setAuthUser(user());
  });

  tearDown(tearDownApiTest);

  Widget buildApp({MySongsQueuePlayer? queuePlayer}) {
    final playableProvider = PlayableProvider();
    final downloadProvider = _FakeDownloadProvider();
    final dataProvider = DataProvider(
      playlistProvider: PlaylistProvider(),
      playlistFolderProvider: PlaylistFolderProvider(),
      playableProvider: playableProvider,
    );

    return MultiProvider(
      providers: [
        Provider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<MySongsProvider>.value(value: provider),
        ChangeNotifierProvider<PlayableProvider>.value(
          value: playableProvider,
        ),
        ChangeNotifierProvider<DataProvider>.value(value: dataProvider),
        Provider<DownloadProvider>.value(value: downloadProvider),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MySongsScreen(queuePlayer: queuePlayer),
      ),
    );
  }

  testWidgets('shows the initial spinner', (tester) async {
    provider.loading = true;

    await tester.pumpWidget(buildApp());
    await tester.pump();

    expect(find.byType(Spinner), findsOneWidget);
    expect(provider.loadCalls, 0);
  });

  testWidgets('loads the first page when it opens', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pump();

    expect(provider.loadCalls, 1);
  });

  testWidgets('shows the empty state and its library action', (tester) async {
    provider.loaded = true;

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text("You haven't uploaded any songs yet."), findsOneWidget);
    expect(find.text('Go to Library'), findsOneWidget);
  });

  testWidgets('shows the error state and retries', (tester) async {
    provider
      ..loaded = true
      ..error = 'boom';

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text("We couldn't load your songs."), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(provider.loadCalls, 1);
  });

  testWidgets('renders the summary and the song rows', (tester) async {
    provider
      ..loaded = true
      ..songs = [
        Song.fake(id: 's1', title: 'First'),
        Song.fake(id: 's2', title: 'Second'),
      ]
      ..summary = const MySongsSummary(songCount: 2, songLength: 3720);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('2 songs · 1 h 2 min'), findsOneWidget);
    expect(find.text('First'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    expect(find.text('Play all'), findsOneWidget);
    expect(find.text('Queue all'), findsOneWidget);
  });

  testWidgets('shows the loading more footer', (tester) async {
    provider
      ..loaded = true
      ..loadingMore = true
      ..songs = [Song.fake(id: 's1', title: 'First')];

    await tester.pumpWidget(buildApp());
    await tester.pump();

    expect(find.text('Loading more songs…'), findsOneWidget);
  });

  testWidgets('play all asks the provider for the queue', (tester) async {
    final queued = Song.fake(id: 's1', title: 'First');
    provider
      ..loaded = true
      ..songs = [queued]
      ..queueResult = [queued];

    var capturedAutoPlay = false;
    await tester.pumpWidget(
      buildApp(
        queuePlayer: (List<Song> songs, {required bool autoPlay}) async {
          capturedAutoPlay = songs.length == 1 && autoPlay;
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Play all'));
    await tester.pumpAndSettle();

    expect(provider.queueCalls, 1);
    expect(capturedAutoPlay, isTrue);
  });

  testWidgets('queue all fills the queue without autoplay', (tester) async {
    final queued = Song.fake(id: 's1', title: 'First');
    provider
      ..loaded = true
      ..songs = [queued]
      ..queueResult = [queued];

    var capturedAutoPlay = true;
    await tester.pumpWidget(
      buildApp(
        queuePlayer: (List<Song> songs, {required bool autoPlay}) async {
          capturedAutoPlay = autoPlay;
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Queue all'));
    await tester.pumpAndSettle();

    expect(provider.queueCalls, 1);
    expect(capturedAutoPlay, isFalse);
  });

  testWidgets('shows the denial state without loading', (tester) async {
    auth.setAuthUser(user(canManageSongs: false));

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This section is only available to accounts that manage songs.',
      ),
      findsOneWidget,
    );
    expect(provider.loadCalls, 0);
  });
}
