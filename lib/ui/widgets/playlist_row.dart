import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/mixins/stream_subscriber.dart';
import 'package:app/models/models.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/screens/screens.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class PlaylistRow extends StatefulWidget {
  final Playlist playlist;

  final void Function()? onTap;

  const PlaylistRow({Key? key, required this.playlist, this.onTap})
      : super(key: key);

  _PlaylistRowState createState() => _PlaylistRowState();
}

class _PlaylistRowState extends State<PlaylistRow> with StreamSubscriber {
  late final PlaylistProvider playlistProvider;
  late Playlist _playlist;

  Offset? _lastTapPosition;

  @override
  initState() {
    super.initState();
    playlistProvider = context.read();
    setState(() => _playlist = widget.playlist);
  }

  void _defaultOnTap() => gotoDetailsScreen(context, playlist: _playlist);

  Future<void> _onLongPress() async {
    final canEdit = _playlist.canEdit;
    final canDelete = _playlist.canDelete;
    if (!canEdit && !canDelete) return;

    HapticFeedback.mediumImpact();

    final l10n = AppLocalizations.of(context);

    final selected = await showFrostedContextMenu<String>(
      context: context,
      position: _lastTapPosition ?? Offset.zero,
      items: [
        if (canEdit)
          FrostedMenuItem(
            value: 'edit',
            icon: CupertinoIcons.pencil,
            label: l10n.commonEdit,
          ),
        if (canDelete)
          FrostedMenuItem(
            value: 'delete',
            icon: CupertinoIcons.trash,
            label: l10n.commonDelete,
            destructive: true,
          ),
      ],
    );

    if (!mounted) return;

    switch (selected) {
      case 'edit':
        await showEditPlaylistDialog(context, playlist: _playlist);
        if (mounted) setState(() {});
        break;
      case 'delete':
        await _confirmAndDelete();
        break;
    }
  }

  Future<void> _confirmAndDelete() async {
    if (!await confirmDeletePlaylist(context, playlist: _playlist)) return;
    if (!mounted) return;
    deletePlaylistWithFeedback(context, playlist: _playlist);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return InkWell(
      onTap: widget.onTap ?? _defaultOnTap,
      onTapDown: (details) => _lastTapPosition = details.globalPosition,
      onLongPress: _onLongPress,
      child: ListTile(
        shape: Border(bottom: Divider.createBorderSide(context)),
        leading: PlaylistThumbnail(playlist: _playlist),
        title: Text(_playlist.name, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          _playlist.isSmart ? l10n.playlistsSmart : l10n.playlistsStandard,
        ),
      ),
    );
  }
}

/// Asks the user to confirm deleting [playlist]. Returns `true` on
/// confirm, `false` on cancel.
Future<bool> confirmDeletePlaylist(
  BuildContext context, {
  required Playlist playlist,
}) async {
  final l10n = AppLocalizations.of(context);

  final confirmed = await showCupertinoDialog<bool>(
    context: context,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: Text(l10n.playlistsDeleteTitle),
      content: Text(l10n.playlistsDeleteMessage(playlist.name)),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l10n.commonCancel),
        ),
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l10n.commonDelete),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Calls [PlaylistProvider.remove] (fire-and-forget, locally optimistic)
/// and shows a 'Playlist deleted' overlay.
void deletePlaylistWithFeedback(
  BuildContext context, {
  required Playlist playlist,
}) {
  context.read<PlaylistProvider>().remove(playlist);
  showOverlay(context, caption: AppLocalizations.of(context).playlistsDeleted);
}

class PlaylistThumbnail extends StatelessWidget {
  final Playlist playlist;

  const PlaylistThumbnail({Key? key, required this.playlist}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return const Icon(
      CupertinoIcons.music_note_list,
      color: Colors.white54,
    );
  }
}
