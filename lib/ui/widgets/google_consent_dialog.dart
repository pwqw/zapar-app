import 'package:app/constants/colors.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/google_sign_in.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/widgets/google_sign_in_error.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Consent for a first-time Google identity. It is not the global legal gate:
/// the server asks for the two documents here, before it creates the user.
class GoogleConsentDialog extends StatefulWidget {
  const GoogleConsentDialog({
    required this.idToken,
    required this.ssoUser,
    required this.legalUrls,
    required this.host,
    super.key,
  });

  final String idToken;
  final SsoUser ssoUser;
  final LegalUrls legalUrls;
  final String host;

  @override
  State<GoogleConsentDialog> createState() => _GoogleConsentDialogState();
}

class _GoogleConsentDialogState extends State<GoogleConsentDialog> {
  late final AuthProvider _auth;
  bool _terms = false;
  bool _privacy = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
  }

  Uri? _resolve(String? path) => widget.legalUrls.resolve(path, widget.host);

  Future<void> _openLink(String? path) async {
    final uri = _resolve(path);
    if (uri == null) return;

    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (opened || !mounted) return;

    setState(() => _error = AppLocalizations.of(context).googleErrorGeneric);
  }

  Future<void> _submit() async {
    if (_submitting || !_terms || !_privacy) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final result = await _auth.completeGoogleConsent(
        idToken: widget.idToken,
        terms: true,
        privacy: true,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = googleSignInErrorMessage(context, error);
      });
    }
  }

  Widget _linkSubtitle(String? path) {
    final uri = _resolve(path);
    if (uri == null) return const SizedBox.shrink();

    return InkWell(
      onTap: _submitting ? null : () => _openLink(path),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          uri.toString(),
          style: const TextStyle(
            color: AppColors.highlight,
            decoration: TextDecoration.underline,
          ),
        ),
      ),
    );
  }

  Widget _account() {
    final avatar = widget.ssoUser.avatar;
    final name = widget.ssoUser.name;
    final email = widget.ssoUser.email;

    return Row(
      children: <Widget>[
        CircleAvatar(
          radius: 24,
          backgroundColor: AppColors.surfaceHigh,
          backgroundImage: avatar == null
              ? null
              : CachedNetworkImageProvider(avatar),
          child: avatar == null
              ? const Icon(Icons.person, color: AppColors.muted)
              : null,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                AppLocalizations.of(context).googleAccountLabel,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              if (name != null)
                Text(name, style: Theme.of(context).textTheme.titleMedium),
              if (email != null)
                Text(email, style: const TextStyle(color: AppColors.muted)),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final canContinue = _terms && _privacy && !_submitting;

    return AlertDialog(
      title: Text(l10n.googleConsentTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _account(),
            const SizedBox(height: 16),
            Text(
              l10n.googleConsentIntro,
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              key: const ValueKey('googleConsentTermsCheckbox'),
              value: _terms,
              onChanged: _submitting
                  ? null
                  : (value) => setState(() => _terms = value ?? false),
              title: Text(l10n.googleConsentTerms),
              subtitle: _linkSubtitle(widget.legalUrls.termsUrl),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
            CheckboxListTile(
              key: const ValueKey('googleConsentPrivacyCheckbox'),
              value: _privacy,
              onChanged: _submitting
                  ? null
                  : (value) => setState(() => _privacy = value ?? false),
              title: Text(l10n.googleConsentPrivacy),
              subtitle: _linkSubtitle(widget.legalUrls.privacyUrl),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.googleConsentCancel),
        ),
        ElevatedButton(
          key: const ValueKey('googleConsentContinueButton'),
          onPressed: canContinue ? _submit : null,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.onHighlight,
                  ),
                )
              : Text(l10n.googleConsentContinue),
        ),
      ],
    );
  }
}
