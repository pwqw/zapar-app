import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

Future<void> showCreatePlaylistFolderDialog(BuildContext context) async {
  final controller = TextEditingController();
  final folderProvider = context.read<PlaylistFolderProvider>();
  final l10n = AppLocalizations.of(context);

  await showFormSheet(
    context,
    title: l10n.playlistsNewFolder,
    submitLabel: l10n.commonCreate,
    canSubmit: () => controller.text.trim().isNotEmpty,
    onSubmit: (sheetContext) async {
      final name = controller.text.trim();
      if (name.isEmpty) return;

      try {
        await folderProvider.create(name: name);
        if (!sheetContext.mounted) return;
        Navigator.pop(sheetContext);
        showOverlay(sheetContext, caption: l10n.folderCreated);
      } catch (_) {
        if (!sheetContext.mounted) return;
        showOverlay(
          sheetContext,
          caption: l10n.commonError,
          message: l10n.folderCreateError,
          icon: Icons.error_outline,
        );
      }
    },
    builder: (context, setState) {
      return FormTextField(
        controller: controller,
        placeholder: l10n.folderNameField,
        autofocus: true,
        onChanged: (_) => setState(() {}),
      );
    },
  );
}
