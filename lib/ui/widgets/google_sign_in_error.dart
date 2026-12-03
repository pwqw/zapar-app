import 'dart:convert';

import 'package:app/exceptions/exceptions.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter/widgets.dart';

String googleSignInErrorMessage(BuildContext context, Object error) {
  final l10n = AppLocalizations.of(context);

  if (error is HttpResponseException) {
    final code = _codeFrom(error.response.body);

    if (code == 'invalid_token') return l10n.googleErrorInvalidToken;
    if (code == 'email_unverified') return l10n.googleErrorEmailUnverified;
    if (code == 'consent_unavailable') {
      return l10n.googleErrorConsentUnavailable;
    }
    if (error.response.statusCode == 429) {
      return l10n.googleErrorTooManyAttempts;
    }
  }

  return l10n.googleErrorGeneric;
}

String? _codeFrom(String body) {
  try {
    final decoded = json.decode(body);
    if (decoded is Map) {
      final code = decoded['code'];
      return code is String ? code : null;
    }
  } catch (_) {
    // A non-JSON error body carries no machine code.
  }

  return null;
}
