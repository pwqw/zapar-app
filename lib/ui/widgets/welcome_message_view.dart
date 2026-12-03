import 'dart:async';

import 'package:app/constants/constants.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/welcome_message.dart';
import 'package:app/services/log_service.dart';
import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:url_launcher/url_launcher.dart';

typedef WelcomeLinkLauncher = Future<bool> Function(Uri uri);

class WelcomeMessageView extends StatelessWidget {
  const WelcomeMessageView({
    super.key,
    required this.message,
    this.baseUri,
    this.launcher,
  });

  static final RegExp _placeholder = RegExp(r'\{([^{}]+)\}');

  final WelcomeMessage message;
  final Uri? baseUri;
  final WelcomeLinkLauncher? launcher;

  @override
  Widget build(BuildContext context) {
    if (message.isEmpty) return const SizedBox.shrink();

    final base =
        baseUri ??
        Uri.tryParse(preferences.host ?? AppStrings.defaultHost) ??
        Uri.parse(AppStrings.defaultHost);
    final theme = Theme.of(context);

    return Semantics(
      container: true,
      label: AppLocalizations.of(context).welcomeMessageLabel,
      child: Html(
        data: renderBody(message, baseUri: base),
        style: {
          'body': Style().copyWith(
            color: AppColors.text,
            padding: HtmlPaddings.zero,
            margin: Margins.zero,
            fontSize: FontSize(theme.textTheme.bodyMedium?.fontSize ?? 14.0),
            lineHeight: LineHeight.number(1.4),
            textAlign: TextAlign.center,
          ),
          'a': Style().copyWith(
            color: AppColors.highlight,
            textDecoration: TextDecoration.none,
          ),
        },
        onLinkTap: (url, _, __) =>
            unawaited(openLink(url, baseUri: base, launcher: launcher)),
      ),
    );
  }

  static String renderBody(WelcomeMessage message, {required Uri baseUri}) {
    final body = message.body;
    if (body == null) return '';

    final variables = <String, WelcomeVariable>{
      for (final variable in message.variables) variable.name: variable,
    };

    return body.replaceAllMapped(_placeholder, (match) {
      final name = match.group(1)!;
      final variable = variables[name];
      if (variable == null) return match.group(0)!;

      final label = _escapeText(variable.name);
      final link = resolveLink(variable.url, baseUri: baseUri);
      if (link == null) return label;

      return '<a href="${_escapeAttribute(link.toString())}">$label</a>';
    });
  }

  static Uri? resolveLink(
    String? rawUrl, {
    required Uri baseUri,
    bool allowMailto = false,
  }) {
    final raw = rawUrl?.trim();
    if (raw == null || raw.isEmpty) return null;

    final parsed = Uri.tryParse(raw);
    if (parsed == null) return null;

    final scheme = parsed.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') {
      if (parsed.host.isEmpty || parsed.userInfo.isNotEmpty) return null;
      return parsed;
    }

    if (scheme == 'mailto') {
      if (!allowMailto || parsed.path.isEmpty) return null;
      return parsed;
    }

    if (scheme.isNotEmpty) return null;
    if (!raw.startsWith('/') || raw.startsWith('//')) return null;

    final resolved = baseUri.resolveUri(parsed);
    if (resolved.scheme != 'http' && resolved.scheme != 'https') return null;
    if (resolved.host.isEmpty || resolved.userInfo.isNotEmpty) return null;

    return resolved;
  }

  static Future<bool> openLink(
    String? rawUrl, {
    required Uri baseUri,
    WelcomeLinkLauncher? launcher,
  }) async {
    final uri = resolveLink(rawUrl, baseUri: baseUri, allowMailto: true);
    if (uri == null) return false;

    final launch =
        launcher ??
        (Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

    try {
      final opened = await launch(uri);
      if (!opened) {
        LogService.instance.warning('Welcome message link did not open');
      }
      return opened;
    } catch (error, stackTrace) {
      LogService.instance.warning(
        'Welcome message link failed (${error.runtimeType})',
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  static String _escapeText(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static String _escapeAttribute(String value) =>
      _escapeText(value).replaceAll('"', '&quot;').replaceAll("'", '&#39;');
}
