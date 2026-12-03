import 'package:app/providers/providers.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

List<SingleChildWidget> buildKoelSingleChildProviders({
  AuthProvider? authProvider,
  ConsentProvider? consentProvider,
  LocaleProvider? localeProvider,
}) {
  return [
    authProvider == null
        ? Provider(create: (_) => AuthProvider())
        : Provider<AuthProvider>.value(value: authProvider),
    consentProvider == null
        ? ChangeNotifierProvider(
            create: (_) => ConsentProvider(),
            lazy: false,
          )
        : ChangeNotifierProvider.value(
            value: consentProvider,
          ),
    localeProvider == null
        ? ChangeNotifierProvider(
            create: (_) => LocaleProvider(),
            lazy: false,
          )
        : ChangeNotifierProvider.value(value: localeProvider),
    ChangeNotifierProvider(create: (_) => BrandingProvider()),
    ChangeNotifierProvider(create: (_) => WelcomeMessageProvider()),
    ChangeNotifierProvider(create: (_) => ArtistProvider()),
    ChangeNotifierProvider(create: (context) => PlayableProvider()),
    Provider(create: (_) => MediaInfoProvider()),
    ChangeNotifierProvider(
      create: (context) => PlaylistProvider(),
    ),
    ChangeNotifierProvider(
      create: (context) => PlaylistFolderProvider(),
    ),
    ChangeNotifierProvider(
      create: (context) => DataProvider(
        playlistProvider: context.read<PlaylistProvider>(),
        playlistFolderProvider: context.read<PlaylistFolderProvider>(),
        playableProvider: context.read<PlayableProvider>(),
      ),
    ),
    // Download files should always be available to adapt to login/logout and
    // offline mode.
    Provider(
        create: (context) => DownloadProvider(
              playableProvider: context.read<PlayableProvider>(),
              allowsDownload: () => context.read<DataProvider>().allowsDownload,
              isAnonymousSession: () =>
                  context.read<AuthProvider>().isAnonymous,
            ),
        lazy: false),
    ChangeNotifierProvider(create: (context) => AlbumProvider()),
    ChangeNotifierProvider(
      create: (context) => FavoriteProvider(
        playableProvider: context.read<PlayableProvider>(),
        downloadProvider: context.read<DownloadProvider>(),
      ),
    ),
    ChangeNotifierProvider(
      create: (context) => RecentlyPlayedProvider(
        playableProvider: context.read<PlayableProvider>(),
      ),
    ),
    ChangeNotifierProvider(create: (_) => MySongsProvider()),
    ChangeNotifierProvider(
      create: (context) => InteractionProvider(
        playableProvider: context.read<PlayableProvider>(),
        recentlyPlayedProvider: context.read<RecentlyPlayedProvider>(),
        downloadProvider: context.read<DownloadProvider>(),
      ),
      // By setting lazy to false, we ensure that the provider is initialized
      // before the app is launched. This makes sure that the provider listens
      // to the audio handler's state changes.
      lazy: false,
    ),
    ChangeNotifierProvider(
      create: (context) => SearchProvider(
        playableProvider: context.read<PlayableProvider>(),
        artistProvider: context.read<ArtistProvider>(),
        albumProvider: context.read<AlbumProvider>(),
      ),
    ),
    ChangeNotifierProvider(
      create: (context) => OverviewProvider(
        playableProvider: context.read<PlayableProvider>(),
        albumProvider: context.read<AlbumProvider>(),
        artistProvider: context.read<ArtistProvider>(),
        recentlyPlayedProvider: context.read<RecentlyPlayedProvider>(),
      ),
    ),
    ChangeNotifierProvider(
      create: (context) => DownloadSyncProvider(
        downloadProvider: context.read<DownloadProvider>(),
        playableProvider: context.read<PlayableProvider>(),
      ),
    ),
    ChangeNotifierProvider(create: (context) => PodcastProvider()),
    ChangeNotifierProvider(create: (context) => GenreProvider()),
    ChangeNotifierProvider(create: (context) => RadioStationProvider()),
    ChangeNotifierProvider(create: (context) => RadioPlayerProvider()),
    ChangeNotifierProvider(
      create: (context) => PlayableListScreenProvider(
        playableProvider: context.read<PlayableProvider>(),
        searchProvider: context.read<SearchProvider>(),
      ),
    ),
  ];
}
