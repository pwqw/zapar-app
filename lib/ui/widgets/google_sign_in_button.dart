import 'package:app/constants/colors.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/screens/data_loading.dart';
import 'package:app/ui/screens/two_factor_challenge.dart';
import 'package:app/ui/widgets/google_consent_dialog.dart';
import 'package:app/ui/widgets/google_sign_in_error.dart';
import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:provider/provider.dart';

/// Android-only entry point for Google Sign-In. It stays invisible when the
/// build has no server client id or when the platform has no native flow.
class GoogleSignInButton extends StatefulWidget {
  const GoogleSignInButton({this.host, this.onAuthenticated, super.key});

  final String? host;
  final VoidCallback? onAuthenticated;

  @override
  State<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<GoogleSignInButton> {
  bool _busy = false;

  String _resolveHost() {
    var host = widget.host?.trim() ?? '';
    if (host.isEmpty) host = preferences.host ?? '';

    host = host.replaceAll(RegExp(r'/+$'), '');
    if (!host.startsWith('http://') && !host.startsWith('https://')) {
      host = 'https://$host';
    }

    return host;
  }

  Future<void> _start() async {
    if (_busy) return;

    final auth = context.read<AuthProvider>();
    final service = auth.googleSignInService;
    if (!service.isSupported || !service.isConfigured) return;

    setState(() => _busy = true);

    try {
      final idToken = await service.getIdToken();
      if (!mounted || idToken == null || idToken.isEmpty) return;

      final host = _resolveHost();
      preferences.host = host;

      final result = await auth.signInWithGoogle(idToken: idToken);
      if (!mounted) return;

      await _handleResult(result, host);
    } catch (error) {
      if (!mounted) return;
      _showError(googleSignInErrorMessage(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleResult(GoogleSignInResult result, String host) async {
    switch (result) {
      case GoogleSignInSuccess():
        await context.read<AuthProvider>().tryGetAuthUser();
        if (!mounted) return;
        _finish();
        return;
      case GoogleSignInTwoFactor():
        if (!mounted) return;
        await Navigator.of(context).push(
          CupertinoPageRoute(
            builder: (_) => TwoFactorChallengeScreen(
              host: host,
              loginToken: result.challenge.loginToken,
            ),
          ),
        );
        return;
      case GoogleSignInConsentRequired():
        if (!mounted) return;
        final consent = await showDialog<GoogleSignInResult>(
          context: context,
          builder: (_) => GoogleConsentDialog(
            idToken: result.idToken,
            ssoUser: result.ssoUser,
            legalUrls: result.legalUrls,
            host: host,
          ),
        );
        if (consent == null || !mounted) return;
        await _handleResult(consent, host);
        return;
    }
  }

  void _finish() {
    final callback = widget.onAuthenticated;
    if (callback != null) {
      callback();
      return;
    }

    Navigator.of(
      context,
      rootNavigator: true,
    ).pushReplacementNamed(DataLoadingScreen.routeName);
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final service = auth.googleSignInService;
    if (!service.isSupported || !service.isConfigured) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context);

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        key: const ValueKey('googleSignInButton'),
        onPressed: _busy ? null : _start,
        child: _busy
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const SpinKitThreeBounce(
                    color: AppColors.highlight,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Text(l10n.googleSigningIn),
                ],
              )
            : Text(l10n.googleContinue),
      ),
    );
  }
}
