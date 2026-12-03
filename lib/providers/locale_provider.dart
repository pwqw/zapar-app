import 'dart:ui';

import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:timeago/timeago.dart' as timeago;

/// Owns the language the app renders in.
///
/// A `null` locale means "follow the device". The provider persists the
/// explicit choice so a relaunch keeps it, and exposes a resolved language tag
/// (`en` or `es`) for anything that needs a locale outside a `BuildContext`
/// (date and number formatting, the API `locale` field).
class LocaleProvider extends ChangeNotifier {
  LocaleProvider({Locale? systemLocale}) : _systemLocale = systemLocale {
    _applyIntlLocale();
  }

  final Locale? _systemLocale;

  Locale? _locale;

  Locale? get locale => _locale;

  /// Persisted representation: `system`, `en` or `es`.
  String get storedValue => _locale?.languageCode ?? 'system';

  /// The supported language tag (`en` or `es`) for the active locale.
  String get languageTag => resolveLanguageTag(_locale ?? systemLocale);

  /// The device locale, resolved to a supported language when unsupported.
  Locale get systemLocale =>
      _systemLocale ?? PlatformDispatcher.instance.locale;

  Future<void> load() async {
    final stored = preferences.locale;
    _locale = switch (stored) {
      'en' => const Locale('en'),
      'es' => const Locale('es'),
      _ => null,
    };
    _applyIntlLocale();
    notifyListeners();
  }

  Future<void> setLocale(Locale? locale) async {
    _locale = locale;
    preferences.locale = locale?.languageCode;
    _applyIntlLocale();
    notifyListeners();
  }

  void _applyIntlLocale() {
    final tag = languageTag;

    Intl.defaultLocale = tag;
    timeago.setLocaleMessages('en', timeago.EnMessages());
    timeago.setLocaleMessages('es', timeago.EsMessages());
    timeago.setDefaultLocale(tag);
  }

  /// Every language the app ships; anything else falls back to English.
  static String resolveLanguageTag(Locale locale) =>
      locale.languageCode == 'es' ? 'es' : 'en';
}
