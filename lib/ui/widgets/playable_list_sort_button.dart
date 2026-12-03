import 'package:app/constants/constants.dart';
import 'package:app/enums.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/values/values.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

// ignore: must_be_immutable
class SortButton extends StatelessWidget {
  final List<String> fields;
  final void Function(PlayableSortConfig sortConfig)? onMenuItemSelected;
  String currentField;
  SortOrder currentOrder;

  static const sortFields = {
    'position',
    'track',
    'disc',
    'title',
    'name',
    'album_name',
    'artist_name',
    'created_at',
    'length',
    'year',
  };

  SortButton({
    Key? key,
    required this.fields,
    required this.currentField,
    required this.currentOrder,
    this.onMenuItemSelected,
  }) : super(key: key) {
    assert(fields.isNotEmpty);
    assert(fields.every(sortFields.contains));
    assert(fields.contains(currentField));
  }

  static Map<String, String> labels(AppLocalizations l10n) => {
        'position': l10n.sortCustomOrder,
        'track': l10n.sortTrackNumber,
        'disc': l10n.sortDiscNumber,
        'title': l10n.sortTitle,
        'name': l10n.sortName,
        'album_name': l10n.sortAlbumOrPodcast,
        'artist_name': l10n.sortArtist,
        'created_at': l10n.sortRecentlyAdded,
        'length': l10n.sortLength,
        'year': l10n.sortYear,
      };

  PopupMenuItem<String> buildMenuItem(String field, String label) {
    final active = field == currentField;
    final style = active ? const TextStyle(color: AppColors.white) : null;

    return PopupMenuItem<String>(
      value: field,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 20,
            child: Text(
              active ? (currentOrder == SortOrder.asc ? '↓ ' : '↑ ') : '',
              style: style,
            ),
          ),
          Text(label, style: style),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sortLabels = labels(AppLocalizations.of(context));

    return PopupMenuButton<String>(
      offset: const Offset(-12, 48),
      icon: const Icon(CupertinoIcons.sort_down),
      onSelected: (item) {
        if (item == currentField) {
          currentOrder =
              currentOrder == SortOrder.asc ? SortOrder.desc : SortOrder.asc;
        } else {
          currentOrder = SortOrder.asc;
        }

        currentField = item;

        onMenuItemSelected?.call(
          PlayableSortConfig(field: item, order: currentOrder),
        );
      },
      itemBuilder: (_) {
        return fields
            .expand<PopupMenuEntry<String>>((field) => [
                  buildMenuItem(field, sortLabels[field]!),
                  const PopupMenuDivider(height: .5),
                ])
            .toList()
          ..removeLast();
      },
    );
  }
}
