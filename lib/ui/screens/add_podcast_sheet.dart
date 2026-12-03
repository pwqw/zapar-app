import 'package:app/exceptions/http_response_exception.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

Future<void> showAddPodcastDialog(BuildContext context) async {
  final urlController = TextEditingController();
  final podcastProvider = context.read<PodcastProvider>();
  final l10n = AppLocalizations.of(context);

  await showFormSheet(
    context,
    title: l10n.addPodcastTitle,
    submitLabel: l10n.addPodcastSubmit,
    canSubmit: () => urlController.text.trim().isNotEmpty,
    onSubmit: (sheetContext) async {
      final url = urlController.text.trim();
      if (url.isEmpty) return;

      try {
        await podcastProvider.add(url: url);
        if (!sheetContext.mounted) return;
        Navigator.pop(sheetContext);
        showOverlay(sheetContext, caption: l10n.podcastAdded);
      } catch (e) {
        if (!sheetContext.mounted) return;
        final message =
            e is HttpResponseException && e.response.statusCode == 409
                ? l10n.podcastAlreadySubscribed
                : l10n.podcastAddError;
        showOverlay(
          sheetContext,
          caption: l10n.commonError,
          message: message,
          icon: CupertinoIcons.exclamationmark_triangle,
        );
      }
    },
    builder: (context, setState) {
      return FormTextField(
        controller: urlController,
        placeholder: l10n.addPodcastUrlField,
        keyboardType: TextInputType.url,
        autofocus: true,
        onChanged: (_) => setState(() {}),
      );
    },
  );
}
