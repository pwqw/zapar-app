import 'package:app/constants/constants.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/main.dart';
import 'package:app/models/models.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/screens/library.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' hide AppBar;
import 'package:provider/provider.dart';

typedef MySongsQueuePlayer = Future<void> Function(
  List<Song> songs, {
  required bool autoPlay,
});

class MySongsScreen extends StatefulWidget {
  static const routeName = '/my-songs';

  final MySongsQueuePlayer? queuePlayer;

  const MySongsScreen({Key? key, this.queuePlayer}) : super(key: key);

  @override
  State<MySongsScreen> createState() => _MySongsScreenState();
}

class _MySongsScreenState extends State<MySongsScreen> {
  late final MySongsProvider _provider;
  final _scrollController = ScrollController();
  var _replacingQueue = false;

  @override
  void initState() {
    super.initState();

    _provider = context.read<MySongsProvider>();
    _scrollController.addListener(_onScroll);

    final user = context.read<AuthProvider>().maybeAuthUser;
    final canManage = user != null && user.canManageSongs && !user.isAnonymous;

    if (canManage && !_provider.loaded && !_provider.loading) {
      _provider.load();
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels + 320 >=
        _scrollController.position.maxScrollExtent) {
      _provider.loadMore();
    }
  }

  Future<void> _startQueue(
    AppLocalizations l10n, {
    required bool autoPlay,
  }) async {
    if (_replacingQueue) return;

    setState(() => _replacingQueue = true);

    try {
      final songs = await _provider.queue(
        sort: MySongsProvider.defaultSort,
        order: MySongsProvider.defaultOrder,
      );

      if (!mounted || songs.isEmpty) return;

      final queuePlayer = widget.queuePlayer;

      if (queuePlayer != null) {
        await queuePlayer(songs, autoPlay: autoPlay);
      } else {
        await audioHandler.replaceQueue(songs, autoPlay: autoPlay);
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.mySongsQueueError)),
      );
    } finally {
      if (mounted) setState(() => _replacingQueue = false);
    }
  }

  void _goToLibrary() {
    final navigator = Navigator.of(context);

    if (navigator.canPop()) {
      navigator.pop();
      return;
    }

    navigator.pushReplacementNamed(LibraryScreen.routeName);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = context.watch<AuthProvider>().maybeAuthUser;
    final allowed = user != null && user.canManageSongs && !user.isAnonymous;

    return Scaffold(
      body: GradientDecoratedContainer(
        child: allowed ? _buildAllowed(l10n) : _buildDenied(l10n),
      ),
    );
  }

  Widget _buildAllowed(AppLocalizations l10n) {
    return Consumer<MySongsProvider>(
      builder: (_, provider, __) {
        if (provider.loading && provider.songs.isEmpty) {
          return _StateShell(
            title: l10n.mySongsTitle,
            onBack: _goToLibrary,
            child: const Center(child: Spinner()),
          );
        }

        if (provider.error != null && provider.songs.isEmpty) {
          return _CenteredState(
            title: l10n.mySongsTitle,
            onBack: _goToLibrary,
            message: l10n.mySongsError,
            actionLabel: l10n.mySongsRetry,
            onAction: () => provider.load(),
          );
        }

        if (provider.songs.isEmpty) {
          return _CenteredState(
            title: l10n.mySongsTitle,
            onBack: _goToLibrary,
            message: l10n.mySongsEmpty,
            actionLabel: l10n.mySongsEmptyCta,
            onAction: _goToLibrary,
          );
        }

        final summary = provider.summary;
        final summaryText =
            summary == null ? null : _summaryText(l10n, summary);
        final busy = _replacingQueue;

        return PullToRefresh(
          onRefresh: () => provider.load(),
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              AppBar(
                headingText: l10n.mySongsTitle,
                backgroundImage: backgroundImageFromPlayables(provider.songs),
              ),
              if (summaryText != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimensions.hPadding,
                      8,
                      AppDimensions.hPadding,
                      0,
                    ),
                    child: Text(
                      summaryText,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppDimensions.hPadding,
                    12,
                    AppDimensions.hPadding,
                    8,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: CupertinoButton(
                          padding: EdgeInsets.zero,
                          color: AppColors.overlay,
                          borderRadius: BorderRadius.circular(100),
                          onPressed: busy
                              ? null
                              : () => _startQueue(l10n, autoPlay: true),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              const Icon(
                                CupertinoIcons.play_fill,
                                size: 18,
                                color: Colors.white70,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                l10n.mySongsPlayAll,
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: CupertinoButton(
                          padding: EdgeInsets.zero,
                          color: AppColors.overlay,
                          borderRadius: BorderRadius.circular(100),
                          onPressed: busy
                              ? null
                              : () => _startQueue(l10n, autoPlay: false),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              const Icon(
                                CupertinoIcons.text_badge_plus,
                                size: 18,
                                color: Colors.white70,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                l10n.mySongsQueueAll,
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPlayableList(playables: provider.songs),
              if (provider.loadingMore)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        const Spinner(size: 16),
                        const SizedBox(width: 12),
                        Text(
                          l10n.mySongsLoadingMore,
                          style: const TextStyle(color: Colors.white54),
                        ),
                      ],
                    ),
                  ),
                ),
              if (provider.error != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.hPadding,
                      vertical: 16,
                    ),
                    child: Column(
                      children: <Widget>[
                        Text(
                          l10n.mySongsError,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white54),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => provider.load(),
                          child: Text(l10n.mySongsRetry),
                        ),
                      ],
                    ),
                  ),
                ),
              const BottomSpace(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDenied(AppLocalizations l10n) {
    return _CenteredState(
      title: l10n.mySongsTitle,
      onBack: _goToLibrary,
      message: l10n.mySongsDenied,
      actionLabel: l10n.mySongsEmptyCta,
      onAction: _goToLibrary,
    );
  }

  String _summaryText(AppLocalizations l10n, MySongsSummary summary) {
    final duration = summary.duration;
    final durationText = l10n.mySongsDuration(
      duration.inHours,
      duration.inMinutes.remainder(60),
    );

    return l10n.mySongsSummary(summary.songCount, durationText);
  }
}

class _StateShell extends StatelessWidget {
  final String title;
  final VoidCallback onBack;
  final Widget child;

  const _StateShell({
    required this.title,
    required this.onBack,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, AppDimensions.hPadding, 4),
            child: Row(
              children: <Widget>[
                IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: onBack,
                  icon: const Icon(CupertinoIcons.back),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _CenteredState extends StatelessWidget {
  final String title;
  final VoidCallback onBack;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _CenteredState({
    required this.title,
    required this.onBack,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return _StateShell(
      title: title,
      onBack: onBack,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.hPadding,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: onAction,
                child: Text(actionLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
