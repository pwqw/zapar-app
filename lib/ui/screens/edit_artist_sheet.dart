import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/models.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

Future<void> showEditArtistDialog(
  BuildContext context, {
  required Artist artist,
}) async {
  final nameController = TextEditingController(text: artist.name);
  final artistProvider = context.read<ArtistProvider>();
  final l10n = AppLocalizations.of(context);

  await showFormSheet(
    context,
    title: l10n.editArtistTitle,
    submitLabel: l10n.commonSave,
    canSubmit: () => nameController.text.trim().isNotEmpty,
    onSubmit: (sheetContext) async {
      final name = nameController.text.trim();
      if (name.isEmpty) return;

      try {
        await artistProvider.update(artist, name: name);
        if (!sheetContext.mounted) return;
        Navigator.pop(sheetContext);
        showOverlay(sheetContext, caption: l10n.artistUpdated);
      } catch (_) {
        if (!sheetContext.mounted) return;
        showOverlay(
          sheetContext,
          caption: l10n.commonError,
          message: l10n.artistUpdateError,
          icon: Icons.error_outline,
        );
      }
    },
    builder: (context, setState) {
      return Column(
        children: [
          FormTextField(
            controller: nameController,
            placeholder: l10n.artistNameField,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
        ],
      );
    },
  );
}
