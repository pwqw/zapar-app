import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/screens/screens.dart';
import 'package:app/utils/route_state.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class OopsBox extends StatelessWidget {
  static Key retryButtonKey = UniqueKey();
  static Key logOutButtonKey = UniqueKey();

  final void Function()? onRetry;
  final bool showLogOutButton;
  final String? message;

  const OopsBox({
    Key? key,
    this.message,
    this.onRetry,
    this.showLogOutButton = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final l10n = AppLocalizations.of(context);

    return Container(
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              l10n.oopsTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, 16, 24, 16),
              child: RichText(
                textAlign: TextAlign.center,
                text: TextSpan(
                  text: message ?? l10n.oopsMessage,
                ),
              ),
            ),
            Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: <Widget>[
                  if (onRetry != null)
                    ElevatedButton(
                      key: retryButtonKey,
                      onPressed: onRetry,
                      child: Text(l10n.commonRetry),
                    ),
                  if (showLogOutButton)
                    TextButton(
                      key: logOutButtonKey,
                      onPressed: () async {
                        await auth.logout();
                        RouteState.clear();
                        await Navigator.of(
                          context,
                          rootNavigator: true,
                        ).pushNamedAndRemoveUntil(
                          LoginScreen.routeName,
                          (_) => false,
                        );
                      },
                      child: Text(
                        l10n.commonLogOut,
                        style: const TextStyle(color: Colors.white60),
                      ),
                    ),
                ])
          ],
        ),
      ),
    );
  }
}
