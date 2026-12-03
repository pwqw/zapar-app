import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/models.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

/// Asks the user to confirm deleting [station]. Returns `true` on
/// confirm, `false` on cancel.
Future<bool> confirmDeleteRadioStation(
  BuildContext context, {
  required RadioStation station,
}) async {
  final l10n = AppLocalizations.of(context);

  final confirmed = await showCupertinoDialog<bool>(
    context: context,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: Text(l10n.radioDeleteTitle),
      content: Text(l10n.radioDeleteMessage(station.name)),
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

/// Calls [RadioStationProvider.remove] (fire-and-forget, locally
/// optimistic) and shows a 'Station deleted' overlay.
void deleteRadioStationWithFeedback(
  BuildContext context, {
  required RadioStation station,
}) {
  context.read<RadioStationProvider>().remove(station);
  showOverlay(context, caption: AppLocalizations.of(context).radioDeleted);
}
