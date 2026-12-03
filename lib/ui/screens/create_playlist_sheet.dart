import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

Future<void> showCreatePlaylistDialog(BuildContext context) async {
  final nameController = TextEditingController();
  final descController = TextEditingController();
  final playlistProvider = context.read<PlaylistProvider>();
  final folderProvider = context.read<PlaylistFolderProvider>();
  final folders = folderProvider.folders;
  final l10n = AppLocalizations.of(context);
  String? selectedFolderId;

  await showFormSheet(
    context,
    title: l10n.playlistsNew,
    submitLabel: l10n.commonCreate,
    canSubmit: () => nameController.text.trim().isNotEmpty,
    onSubmit: (sheetContext) async {
      final name = nameController.text.trim();
      if (name.isEmpty) return;

      try {
        await playlistProvider.create(
          name: name,
          description: descController.text.trim(),
          folderId: selectedFolderId,
        );
        if (!sheetContext.mounted) return;
        Navigator.pop(sheetContext);
        showOverlay(sheetContext, caption: l10n.playlistsCreated);
      } catch (_) {
        if (!sheetContext.mounted) return;
        showOverlay(
          sheetContext,
          caption: l10n.commonError,
          message: l10n.playlistsCreateError,
          icon: Icons.error_outline,
        );
      }
    },
    builder: (context, setState) {
      return Column(
        children: [
          FormTextField(
            controller: nameController,
            placeholder: l10n.playlistsNameField,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          FormTextField(
            controller: descController,
            placeholder: l10n.playlistsDescriptionField,
            maxLines: 2,
          ),
          if (folders.isNotEmpty) ...[
            const SizedBox(height: 8),
            FormDropdown<String?>(
              value: selectedFolderId,
              items: [null, ...folders.map((f) => f.id)],
              labelBuilder: (id) {
                if (id == null) return l10n.playlistsNoFolder;
                final folder = folders.cast<dynamic>().firstWhere(
                  (f) => f.id == id,
                  orElse: () => null,
                );
                return folder?.name ?? l10n.playlistsNoFolder;
              },
              placeholder: l10n.playlistsNoFolder,
              onChanged: (id) => setState(() => selectedFolderId = id),
            ),
          ],
        ],
      );
    },
  );
}
