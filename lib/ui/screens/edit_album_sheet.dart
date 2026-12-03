import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/models.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

Future<void> showEditAlbumDialog(
  BuildContext context, {
  required Album album,
}) async {
  final nameController = TextEditingController(text: album.name);
  final yearController = TextEditingController(
    text: album.year?.toString() ?? '',
  );
  final albumProvider = context.read<AlbumProvider>();
  final l10n = AppLocalizations.of(context);

  await showFormSheet(
    context,
    title: l10n.editAlbumTitle,
    submitLabel: l10n.commonSave,
    canSubmit: () => nameController.text.trim().isNotEmpty,
    onSubmit: (sheetContext) async {
      final name = nameController.text.trim();
      if (name.isEmpty) return;

      final yearText = yearController.text.trim();
      final year = yearText.isEmpty ? null : int.tryParse(yearText);

      try {
        await albumProvider.update(album, name: name, year: year);
        if (!sheetContext.mounted) return;
        Navigator.pop(sheetContext);
        showOverlay(sheetContext, caption: l10n.albumUpdated);
      } catch (_) {
        if (!sheetContext.mounted) return;
        showOverlay(
          sheetContext,
          caption: l10n.commonError,
          message: l10n.albumUpdateError,
          icon: Icons.error_outline,
        );
      }
    },
    builder: (context, setState) {
      return Column(
        children: [
          FormTextField(
            controller: nameController,
            placeholder: l10n.albumNameField,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          FormTextField(
            controller: yearController,
            placeholder: l10n.albumYearField,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
          ),
        ],
      );
    },
  );
}
