import 'package:app/constants/colors.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/consent_config.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/screens/data_loading.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Entry point for an account-less session. The dialog collects the same two
/// documents the consent gate asks for and then calls the provider; the
/// server owns the localized display name and the session lifetime.
class AnonymousLoginButton extends StatelessWidget {
  const AnonymousLoginButton({Key? key, this.onAuthenticated})
      : super(key: key);

  /// Called after the session is created. When absent, the widget replaces the
  /// current route with [DataLoadingScreen].
  final VoidCallback? onAuthenticated;

  Future<void> _open(BuildContext context) async {
    final authenticated = await showDialog<bool>(
      context: context,
      builder: (_) => const _AnonymousConsentDialog(),
    );

    if (authenticated != true || !context.mounted) return;

    final callback = onAuthenticated;
    if (callback != null) {
      callback();
      return;
    }

    Navigator.of(context, rootNavigator: true)
        .pushReplacementNamed(DataLoadingScreen.routeName);
  }

  @override
  Widget build(BuildContext context) {
    return TextButton(
      key: const ValueKey('anonymousLoginButton'),
      onPressed: () => _open(context),
      child: Text(AppLocalizations.of(context).anonymousButton),
    );
  }
}

class _AnonymousConsentDialog extends StatefulWidget {
  const _AnonymousConsentDialog();

  @override
  State<_AnonymousConsentDialog> createState() =>
      _AnonymousConsentDialogState();
}

class _AnonymousConsentDialogState extends State<_AnonymousConsentDialog> {
  late final ConsentProvider _consent;
  late final AuthProvider _auth;
  bool _terms = false;
  bool _privacy = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();

    _consent = context.read<ConsentProvider>();
    _auth = context.read<AuthProvider>();
    if (_consent.config == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _consent.load();
      });
    }
  }

  Future<void> _openLink(String? url) async {
    if (url == null) return;

    final uri = Uri.tryParse(url);
    if (uri == null) return;

    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).anonymousLinksUnavailable),
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;

    final config = _consent.config;
    if (!_terms || !_privacy || config == null || !config.configured) return;
    if (!config.hasUsableLinks) return;

    setState(() => _submitting = true);

    final locale =
        Localizations.localeOf(context).languageCode == 'es' ? 'es' : 'en';

    try {
      await _auth.loginAnonymously(
        terms: true,
        privacy: true,
        locale: locale,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      await _showErrorDialog();
    }
  }

  Future<void> _showErrorDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(AppLocalizations.of(dialogContext).anonymousTitle),
        content: Text(AppLocalizations.of(dialogContext).anonymousError),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(MaterialLocalizations.of(dialogContext).okButtonLabel),
          ),
        ],
      ),
    );
  }

  Widget _linkSubtitle(ConsentLink link, AppLocalizations l10n) {
    final url = link.url;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (url != null)
          InkWell(
            onTap: () => _openLink(url),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                url,
                style: const TextStyle(
                  color: AppColors.highlight,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        if (!link.isUsable)
          Text(
            l10n.anonymousLinksUnavailable,
            style: const TextStyle(color: AppColors.warning),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final consent = context.watch<ConsentProvider>();
    final config = consent.config;
    final linksUsable = config?.hasUsableLinks ?? false;
    final ready = config != null && config.configured && linksUsable;
    final loading = config == null && consent.checking;
    final canContinue =
        ready && !consent.checking && !_submitting && _terms && _privacy;

    return AlertDialog(
      title: Text(l10n.anonymousTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              l10n.anonymousIntro,
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            if (loading)
              const Center(child: CircularProgressIndicator())
            else if (config == null)
              Text(
                l10n.anonymousLinksUnavailable,
                style: const TextStyle(color: AppColors.warning),
              )
            else ...<Widget>[
              if (!ready)
                Text(
                  l10n.anonymousLinksUnavailable,
                  style: const TextStyle(color: AppColors.warning),
                ),
              CheckboxListTile(
                key: const ValueKey('anonymousTermsCheckbox'),
                value: _terms,
                onChanged: ready
                    ? (value) => setState(() => _terms = value ?? false)
                    : null,
                title: Text(l10n.anonymousTerms),
                subtitle: _linkSubtitle(config.terms, l10n),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
              CheckboxListTile(
                key: const ValueKey('anonymousPrivacyCheckbox'),
                value: _privacy,
                onChanged: ready
                    ? (value) => setState(() => _privacy = value ?? false)
                    : null,
                title: Text(l10n.anonymousPrivacy),
                subtitle: _linkSubtitle(config.privacy, l10n),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed:
              _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.anonymousCancel),
        ),
        ElevatedButton(
          key: const ValueKey('anonymousContinueButton'),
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
              : Text(l10n.anonymousContinue),
        ),
      ],
    );
  }
}
