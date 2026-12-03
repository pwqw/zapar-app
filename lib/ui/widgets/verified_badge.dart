import 'package:app/constants/colors.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// Small verified mark shown next to the signed-in user's own name. It never
/// decorates another account's content; the server only exposes the flag on the
/// current profile.
class VerifiedBadge extends StatelessWidget {
  final double size;

  const VerifiedBadge({Key? key, this.size = 16}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Tooltip(
      message: l10n.verifiedBadge,
      child: Semantics(
        label: l10n.verifiedBadge,
        child: Icon(
          Icons.verified,
          size: size,
          color: AppColors.blue,
        ),
      ),
    );
  }
}
