import 'package:app/constants/colors.dart';
import 'package:app/constants/dimensions.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/consent_config.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/screens/data_loading.dart';
import 'package:app/ui/widgets/gradient_decorated_container.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class ConsentScreen extends StatefulWidget {
  static const routeName = '/consent';

  const ConsentScreen({Key? key}) : super(key: key);

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  bool _termsAccepted = false;
  bool _privacyAccepted = false;
  bool _accepting = false;
  bool _acceptFailed = false;
  late final ConsentProvider _consent;

  @override
  void initState() {
    super.initState();

    _consent = context.read<ConsentProvider>();
    if (_consent.config == null || _consent.status == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _consent.load();
      });
    }
  }

  @override
  void dispose() {
    _consent.hideGate();
    super.dispose();
  }

  Future<void> _openLink(String? url) async {
    if (url == null) return;

    final uri = Uri.tryParse(url);
    if (uri == null) return;

    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.consentLinksUnavailable)),
      );
    }
  }

  Future<void> _retry() async {
    setState(() => _acceptFailed = false);
    await context.read<ConsentProvider>().load();
  }

  Future<void> _accept() async {
    if (!_termsAccepted || !_privacyAccepted || _accepting) return;

    setState(() {
      _accepting = true;
      _acceptFailed = false;
    });

    final consent = context.read<ConsentProvider>();
    final accepted = await consent.accept();
    if (!mounted) return;

    setState(() => _accepting = false);

    if (!accepted) {
      setState(() => _acceptFailed = true);
      return;
    }

    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.consentAccepted)),
    );

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacementNamed(DataLoadingScreen.routeName);
    }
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
            l10n.consentLinksUnavailable,
            style: const TextStyle(color: AppColors.warning),
          ),
      ],
    );
  }

  Widget _errorBlock(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.consentError,
          style: const TextStyle(color: AppColors.danger),
        ),
        TextButton(
          onPressed: _accepting ? null : _retry,
          child: Text(l10n.consentRetry),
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
    final configReady = config?.configured == true && linksUsable;
    final showError = consent.error != null || _acceptFailed;
    final loadingConfig =
        config == null && (consent.checking || consent.error == null);
    final canAccept = configReady &&
        !consent.checking &&
        !_accepting &&
        _termsAccepted &&
        _privacyAccepted;

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(l10n.consentTitle),
        ),
        body: GradientDecoratedContainer(
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.hPadding,
                vertical: AppDimensions.vPadding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    l10n.consentTitle,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.consentIntro,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 20),
                  if (loadingConfig) ...<Widget>[
                    const Center(child: CircularProgressIndicator()),
                    const SizedBox(height: 20),
                  ],
                  if (config == null && !loadingConfig) _errorBlock(l10n),
                  if (config != null && !config.configured)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        l10n.consentNotConfigured,
                        style: const TextStyle(color: AppColors.warning),
                      ),
                    ),
                  if (config != null) ...<Widget>[
                    CheckboxListTile(
                      key: const ValueKey('consentTermsCheckbox'),
                      value: _termsAccepted,
                      onChanged: config.configured
                          ? (value) => setState(
                                () => _termsAccepted = value ?? false,
                              )
                          : null,
                      title: Text(l10n.consentTermsLabel),
                      subtitle: _linkSubtitle(config.terms, l10n),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                    ),
                    CheckboxListTile(
                      key: const ValueKey('consentPrivacyCheckbox'),
                      value: _privacyAccepted,
                      onChanged: config.configured
                          ? (value) => setState(
                                () => _privacyAccepted = value ?? false,
                              )
                          : null,
                      title: Text(l10n.consentPrivacyLabel),
                      subtitle: _linkSubtitle(config.privacy, l10n),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                  if (config != null && showError) ...<Widget>[
                    const SizedBox(height: 8),
                    _errorBlock(l10n),
                  ],
                  const SizedBox(height: 24),
                  ElevatedButton(
                    key: const ValueKey('consent-accept'),
                    onPressed: canAccept ? _accept : null,
                    child: _accepting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.onHighlight,
                            ),
                          )
                        : Text(l10n.consentAccept),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
