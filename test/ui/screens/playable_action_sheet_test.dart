import 'package:app/audio_handler.dart';
import 'package:app/main.dart' as app;
import 'package:app/models/song.dart';
import 'package:app/models/user.dart';
import 'package:app/providers/auth_provider.dart';
import 'package:app/providers/data_provider.dart';
import 'package:app/providers/download_provider.dart';
import 'package:app/providers/favorite_provider.dart';
import 'package:app/providers/playable_provider.dart';
import 'package:app/providers/playlist_folder_provider.dart';
import 'package:app/providers/playlist_provider.dart';
import 'package:app/ui/screens/playable_action_sheet.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:rxdart/rxdart.dart';

import '../../extensions/widget_tester_extension.dart';
import '../../helpers/api_test_setup.dart';
import 'playable_action_sheet_test.mocks.dart';

@GenerateMocks([KoelAudioHandler, DownloadProvider, FavoriteProvider])
void main() {
  late MockKoelAudioHandler audioHandlerMock;
  late MockDownloadProvider downloadProviderMock;
  late MockFavoriteProvider favoriteProviderMock;
  late BehaviorSubject<MediaItem?> mediaItemSubject;
  late Song song;

  setUpAll(initApiTestEnvironment);

  setUp(() {
    setUpApiTest();
    audioHandlerMock = MockKoelAudioHandler();
    downloadProviderMock = MockDownloadProvider();
    favoriteProviderMock = MockFavoriteProvider();
    song = Song.fake(title: 'Alpha', liked: false)..isPublic = false;

    mediaItemSubject = BehaviorSubject<MediaItem?>.seeded(null);
    when(audioHandlerMock.mediaItem).thenAnswer((_) => mediaItemSubject);
    when(audioHandlerMock.queued(any)).thenAnswer((_) async => false);

    app.audioHandler = audioHandlerMock;
  });

  tearDown(() {
    tearDownApiTest();
    mediaItemSubject.close();
  });

  User verifiedManager({dynamic id = 99}) => User(
        id: id,
        name: 'Manager',
        email: 'manager@zap.ar',
        role: 'user',
        abilities: const ['manage songs'],
        verified: true,
      );

  Future<void> _mountSheet(
    WidgetTester tester, {
    required bool downloaded,
    bool anonymous = false,
    bool allowsDownload = true,
    bool plusSurface = false,
    User? user,
    PlayableProvider? playableProvider,
  }) async {
    when(downloadProviderMock.has(playable: song)).thenReturn(downloaded);

    final auth = AuthProvider();
    if (anonymous) {
      auth.setAuthUser(
        User(id: 0, name: 'strange being', email: '', isAnonymous: true),
      );
    } else if (user != null) {
      auth.setAuthUser(user);
    }

    final resolvedPlayableProvider = playableProvider ?? PlayableProvider();
    final dataProvider = DataProvider(
      playlistProvider: PlaylistProvider(),
      playlistFolderProvider: PlaylistFolderProvider(),
      playableProvider: resolvedPlayableProvider,
    )..setFlagsForTesting(
        allowsDownload: allowsDownload,
        plusActive: plusSurface,
        uiFlags: plusSurface ? const {'plus_upgrade': true} : const {},
      );

    await tester.pumpAppWidget(
      MultiProvider(
        providers: [
          Provider<AuthProvider>.value(value: auth),
          Provider<DownloadProvider>.value(value: downloadProviderMock),
          ChangeNotifierProvider<FavoriteProvider>.value(
            value: favoriteProviderMock,
          ),
          Provider<PlayableProvider>.value(value: resolvedPlayableProvider),
          ChangeNotifierProvider<DataProvider>.value(value: dataProvider),
        ],
        child: PlayableActionSheet(playable: song),
      ),
    );
  }

  testWidgets(
    'shows "Download" when the song is not downloaded',
    (tester) async {
      await _mountSheet(tester, downloaded: false);

      expect(find.text('Download'), findsOneWidget);
      expect(find.text('Remove'), findsNothing);
    },
  );

  testWidgets(
    'shows "Remove" when the song is downloaded',
    (tester) async {
      await _mountSheet(tester, downloaded: true);

      expect(find.text('Remove'), findsOneWidget);
      expect(find.text('Download'), findsNothing);
    },
  );

  testWidgets(
    'hides download when the installation disables downloads',
    (tester) async {
      await _mountSheet(tester, downloaded: false, allowsDownload: false);

      expect(find.text('Download'), findsNothing);
      expect(find.text('Remove'), findsNothing);
    },
  );

  testWidgets(
    'shows "Favorite" when the song is not liked',
    (tester) async {
      song = Song.fake(title: 'Alpha', liked: false);
      await _mountSheet(tester, downloaded: false);

      expect(find.text('Favorite'), findsOneWidget);
      expect(find.text('Undo Favorite'), findsNothing);
    },
  );

  testWidgets(
    'shows "Undo Favorite" when the song is liked',
    (tester) async {
      song = Song.fake(title: 'Alpha', liked: true);
      await _mountSheet(tester, downloaded: false);

      expect(find.text('Undo Favorite'), findsOneWidget);
      expect(find.text('Favorite'), findsNothing);
    },
  );

  testWidgets(
    'tapping "Download" delegates to DownloadProvider.download',
    (tester) async {
      when(downloadProviderMock.download(playable: song))
          .thenAnswer((_) async {});

      await _mountSheet(tester, downloaded: false);
      await tester.tap(find.text('Download'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      verify(downloadProviderMock.download(playable: song)).called(1);
      verifyNever(downloadProviderMock.removeForPlayable(song));
    },
  );

  testWidgets(
    'tapping "Remove" delegates to DownloadProvider.removeForPlayable',
    (tester) async {
      when(downloadProviderMock.removeForPlayable(song))
          .thenAnswer((_) async {});

      await _mountSheet(tester, downloaded: true);
      await tester.tap(find.text('Remove'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      verify(downloadProviderMock.removeForPlayable(song)).called(1);
      verifyNever(downloadProviderMock.download(playable: song));
    },
  );

  testWidgets(
    'tapping "Favorite" toggles via FavoriteProvider',
    (tester) async {
      when(favoriteProviderMock.toggleOne(playable: song))
          .thenAnswer((_) async {});

      await _mountSheet(tester, downloaded: false);
      await tester.tap(find.text('Favorite'));
      await tester.pump();

      verify(favoriteProviderMock.toggleOne(playable: song)).called(1);
    },
  );

  testWidgets(
    'an anonymous session hides download, favorite and playlist actions',
    (tester) async {
      await _mountSheet(tester, downloaded: false, anonymous: true);

      expect(find.text('Favorite'), findsNothing);
      expect(find.text('Download'), findsNothing);
      expect(find.text('Add to a Playlist…'), findsNothing);
      expect(find.text('Details'), findsOneWidget);
      expect(find.text('Play Next'), findsOneWidget);
    },
  );

  testWidgets('an unverified user does not see the visibility action',
      (tester) async {
    await _mountSheet(
      tester,
      downloaded: false,
      user: User(
        id: 7,
        name: 'Unverified',
        email: 'u@zap.ar',
        abilities: const ['manage songs'],
      ),
    );

    expect(find.text('Make public'), findsNothing);
    expect(find.text('Make private'), findsNothing);
  });

  testWidgets('a verified user without manage songs or ownership sees nothing',
      (tester) async {
    await _mountSheet(
      tester,
      downloaded: false,
      user: User(
        id: 7,
        name: 'Guest',
        email: 'g@zap.ar',
        role: 'guest',
        verified: true,
      ),
    );

    expect(find.text('Make public'), findsNothing);
    expect(find.text('Make private'), findsNothing);
  });

  testWidgets('a verified owner without manage songs sees the action',
      (tester) async {
    song = Song.fake(title: 'Alpha', liked: false)
      ..isPublic = false
      ..ownerId = '7';

    await _mountSheet(
      tester,
      downloaded: false,
      user: User(
        id: 7,
        name: 'Owner',
        email: 'o@zap.ar',
        role: 'guest',
        verified: true,
      ),
    );

    expect(find.text('Make public'), findsOneWidget);
  });

  testWidgets('publishing sends the exact payload and updates the sheet',
      (tester) async {
    final http = CapturingClient()
      ..willReturn(status: 204)
      ..install();
    final playableProvider = PlayableProvider();

    await _mountSheet(
      tester,
      downloaded: false,
      user: verifiedManager(),
      playableProvider: playableProvider,
    );

    await tester.tap(find.text('Make public'));
    await tester.pumpAndSettle();

    final request = http.requests.single;
    expect(request.method, 'PUT');
    expect(request.url, 'https://koel.test/api/songs/publicize');
    expect(request.jsonBody, {
      'songs': [song.id]
    });
    expect(song.isPublic, isTrue);
    expect(find.text('Make private'), findsOneWidget);
    expect(find.text('Make public'), findsNothing);
  });

  testWidgets('a failed publish keeps the sheet open and shows the error',
      (tester) async {
    CapturingClient()
      ..willReturnRaw(status: 500, body: '{"message":"nope"}')
      ..install();

    await _mountSheet(
      tester,
      downloaded: false,
      user: verifiedManager(),
    );

    await tester.tap(find.text('Make public'));
    await tester.pumpAndSettle();

    expect(song.isPublic, isFalse);
    expect(find.text('Make public'), findsOneWidget);
    expect(
      find.text("Couldn't update visibility. Please try again."),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the sheet never renders a Plus purchase surface',
      (tester) async {
    await _mountSheet(tester, downloaded: false, plusSurface: true);

    expect(
      find.textContaining(
          RegExp('upgrade|buy plus|purchase', caseSensitive: false)),
      findsNothing,
    );
  });
}
