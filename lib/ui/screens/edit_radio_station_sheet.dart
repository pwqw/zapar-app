import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/models.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

Future<void> showEditRadioStationDialog(
  BuildContext context, {
  required RadioStation station,
}) async {
  final nameController = TextEditingController(text: station.name);
  final urlController = TextEditingController(text: station.url);
  final descController = TextEditingController(text: station.description ?? '');
  var isPublic = station.isPublic;
  final stationProvider = context.read<RadioStationProvider>();
  final radioPlayer = context.read<RadioPlayerProvider>();
  final l10n = AppLocalizations.of(context);
  // The sheet also renders outside a signed-in tree (for example in tests or
  // a guest session); without the provider the toggle stays hidden.
  final authUser = context.read<AuthProvider?>()?.maybeAuthUser;

  // Only verified accounts may publish a station; the server enforces the
  // same rule, so the toggle stays hidden instead of failing on save.
  final canPublish = station.canEdit && (authUser?.isVerified ?? false);

  await showFormSheet(
    context,
    title: l10n.radioEditTitle,
    submitLabel: l10n.commonSave,
    canSubmit: () =>
        nameController.text.trim().isNotEmpty &&
        urlController.text.trim().isNotEmpty,
    onSubmit: (sheetContext) async {
      final name = nameController.text.trim();
      final url = urlController.text.trim();
      if (name.isEmpty || url.isEmpty) return;

      // Capture before mutation so we can detect what actually changed
      // and bring the live player into sync.
      final oldUrl = station.url;
      final oldName = station.name;

      try {
        await stationProvider.update(
          station,
          name: name,
          url: url,
          description: descController.text.trim(),
          isPublic: isPublic,
        );

        if (radioPlayer.currentStation?.id == station.id) {
          if (url != oldUrl) {
            radioPlayer.play(station).catchError((_) {});
          } else if (name != oldName) {
            radioPlayer.refreshMediaItem();
          }
        }

        if (!sheetContext.mounted) return;
        Navigator.pop(sheetContext);
        showOverlay(sheetContext, caption: l10n.radioUpdated);
      } catch (_) {
        if (!sheetContext.mounted) return;
        showOverlay(
          sheetContext,
          caption: l10n.commonError,
          message: l10n.radioUpdateError,
          icon: Icons.error_outline,
        );
      }
    },
    builder: (context, setState) {
      return Column(
        children: [
          FormTextField(
            controller: nameController,
            placeholder: l10n.radioNameField,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          FormTextField(
            controller: urlController,
            placeholder: l10n.radioUrlField,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          FormTextField(
            controller: descController,
            placeholder: l10n.playlistsDescriptionField,
            maxLines: 2,
          ),
          const SizedBox(height: 8),
          if (canPublish)
            FormSwitch(
              label: l10n.radioPublic,
              value: isPublic,
              onChanged: (value) => setState(() => isPublic = value),
            ),
        ],
      );
    },
  );
}
