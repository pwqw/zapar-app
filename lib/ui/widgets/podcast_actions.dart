import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/models.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

/// Asks the user to confirm unsubscribing from [podcast]. Returns `true`
/// on confirm, `false` on cancel. Does not call any network-backed code.
Future<bool> confirmUnsubscribePodcast(
  BuildContext context, {
  required Podcast podcast,
}) async {
  final l10n = AppLocalizations.of(context);

  final confirmed = await showCupertinoDialog<bool>(
    context: context,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: Text(l10n.podcastUnsubscribeTitle),
      content: Text(l10n.podcastUnsubscribeMessage(podcast.title)),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l10n.commonCancel),
        ),
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l10n.podcastUnsubscribe),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Calls [PodcastProvider.unsubscribePodcast] and shows a success or
/// error overlay. The caller is responsible for confirming with the
/// user beforehand (see [confirmUnsubscribePodcast]).
Future<void> unsubscribePodcastWithFeedback(
  BuildContext context, {
  required Podcast podcast,
}) async {
  try {
    await context.read<PodcastProvider>().unsubscribePodcast(podcast);
    if (context.mounted) {
      showOverlay(
        context,
        caption: AppLocalizations.of(context).podcastUnsubscribed,
      );
    }
  } catch (_) {
    if (context.mounted) {
      final l10n = AppLocalizations.of(context);
      showOverlay(
        context,
        caption: l10n.commonError,
        message: l10n.podcastUnsubscribeError,
        icon: CupertinoIcons.exclamationmark_triangle,
      );
    }
  }
}
