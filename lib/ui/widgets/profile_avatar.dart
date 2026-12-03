import 'package:app/constants/colors.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/main.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/screens/screens.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:app/utils/route_state.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

enum ProfileAvatarMenuItems {
  clearDownloads,
  logout,
  createAccount,
  language,
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({Key? key}) : super(key: key);

  void logout(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    showCupertinoDialog(
      context: context,
      builder: (BuildContext context) {
        return CupertinoAlertDialog(
          title: Text(l10n.profileLogOutTitle),
          actions: <Widget>[
            CupertinoDialogAction(
              child: Text(l10n.commonCancel),
              onPressed: () => Navigator.pop(context),
            ),
            CupertinoDialogAction(
              child: Text(l10n.commonConfirm),
              isDestructiveAction: true,
              onPressed: () async {
                await context.read<AuthProvider>().logout();
                await audioHandler.cleanUpUponLogout();
                RouteState.clear();
                Navigator.of(
                  context,
                  rootNavigator: true,
                ).pushNamedAndRemoveUntil(LoginScreen.routeName, (_) => false);
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (buttonContext) => IconButton(
        icon: const Icon(CupertinoIcons.person_alt_circle, size: 24),
        onPressed: () async {
          final box = buttonContext.findRenderObject() as RenderBox?;
          final origin = box == null
              ? Offset.zero
              : box.localToGlobal(Offset.zero) + Offset(0, box.size.height);

          final auth = buttonContext.read<AuthProvider>();
          final l10n = AppLocalizations.of(buttonContext);
          final authUser = auth.maybeAuthUser;
          final header = authUser == null ||
                  authUser.isAnonymous ||
                  authUser.name.trim().isEmpty
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      child: Text(
                        authUser.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (authUser.isVerified) ...[
                      const SizedBox(width: 6),
                      const VerifiedBadge(),
                    ],
                  ],
                );
          final items = auth.isAnonymous
              ? <FrostedMenuItem<ProfileAvatarMenuItems>>[
                  FrostedMenuItem(
                    value: ProfileAvatarMenuItems.createAccount,
                    icon: CupertinoIcons.person_add,
                    label: l10n.anonymousCreateAccount,
                  ),
                  FrostedMenuItem(
                    value: ProfileAvatarMenuItems.language,
                    icon: CupertinoIcons.globe,
                    label: l10n.languageTitle,
                  ),
                ]
              : <FrostedMenuItem<ProfileAvatarMenuItems>>[
                  FrostedMenuItem(
                    value: ProfileAvatarMenuItems.clearDownloads,
                    icon: CupertinoIcons.cloud_download,
                    label: l10n.profileClearDownloads,
                  ),
                  FrostedMenuItem(
                    value: ProfileAvatarMenuItems.language,
                    icon: CupertinoIcons.globe,
                    label: l10n.languageTitle,
                  ),
                  FrostedMenuItem(
                    value: ProfileAvatarMenuItems.logout,
                    icon: CupertinoIcons.square_arrow_right,
                    label: l10n.profileLogOut,
                    destructive: true,
                  ),
                ];

          final selected = await showFrostedContextMenu<ProfileAvatarMenuItems>(
            context: buttonContext,
            position: origin,
            items: items,
            header: header,
          );
          if (!buttonContext.mounted) return;

          switch (selected) {
            case ProfileAvatarMenuItems.clearDownloads:
              buttonContext.read<DownloadProvider>().clear();
              break;
            case ProfileAvatarMenuItems.logout:
              logout(buttonContext);
              break;
            case ProfileAvatarMenuItems.createAccount:
              // Keep the anonymous token: signing in later replaces it and
              // cancelling this screen never destroys the session.
              Navigator.of(buttonContext, rootNavigator: true)
                  .pushNamedAndRemoveUntil(
                LoginScreen.routeName,
                (_) => false,
              );
              break;
            case ProfileAvatarMenuItems.language:
              showLanguageDialog(buttonContext);
              break;
            case null:
              break;
          }
        },
      ),
    );
  }
}
