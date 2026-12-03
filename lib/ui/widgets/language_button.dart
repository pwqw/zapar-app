import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/providers/providers.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Toolbar button that opens the language selector.
class LanguageButton extends StatelessWidget {
  const LanguageButton({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return IconButton(
      key: const ValueKey('languageButton'),
      icon: const Icon(CupertinoIcons.globe, size: 22),
      tooltip: l10n.languageTitle,
      onPressed: () => showLanguageDialog(context),
    );
  }
}

/// Opens the language dialog. Every entry point shares this single dialog.
Future<void> showLanguageDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  final localeProvider = context.read<LocaleProvider>();

  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final selected = localeProvider.storedValue;

      Future<void> apply(Locale? locale) async {
        Navigator.pop(dialogContext);
        await localeProvider.setLocale(locale);
      }

      return SimpleDialog(
        title: Text(l10n.languageTitle),
        children: [
          _LanguageOption(
            key: const ValueKey('languageSystem'),
            label: l10n.languageSystem,
            selected: selected == 'system',
            onTap: () => apply(null),
          ),
          _LanguageOption(
            key: const ValueKey('languageEnglish'),
            label: l10n.languageEnglish,
            selected: selected == 'en',
            onTap: () => apply(const Locale('en')),
          ),
          _LanguageOption(
            key: const ValueKey('languageSpanish'),
            label: l10n.languageSpanish,
            selected: selected == 'es',
            onTap: () => apply(const Locale('es')),
          ),
        ],
      );
    },
  );
}

class _LanguageOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _LanguageOption({
    Key? key,
    required this.label,
    required this.selected,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SimpleDialogOption(
      onPressed: onTap,
      child: Row(
        children: [
          Expanded(child: Text(label)),
          if (selected) const Icon(CupertinoIcons.check_mark, size: 18),
        ],
      ),
    );
  }
}
