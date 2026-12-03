import 'package:app/providers/locale_provider.dart';
import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/api_test_setup.dart';

void main() {
  setUpAll(initApiTestEnvironment);

  setUp(() => preferences.locale = null);

  tearDown(() => preferences.locale = null);

  test('defaults to the system locale', () {
    final provider = LocaleProvider(systemLocale: const Locale('es', 'AR'));

    expect(provider.locale, isNull);
    expect(provider.storedValue, 'system');
    expect(provider.languageTag, 'es');
  });

  test('falls back to English for an unsupported system language', () {
    final provider = LocaleProvider(systemLocale: const Locale('fr', 'FR'));

    expect(provider.languageTag, 'en');
  });

  test('persists an explicit language and reloads it', () async {
    final provider = LocaleProvider(systemLocale: const Locale('en'));
    await provider.setLocale(const Locale('es'));

    expect(provider.locale, const Locale('es'));
    expect(provider.storedValue, 'es');
    expect(provider.languageTag, 'es');
    expect(preferences.locale, 'es');

    final reloaded = LocaleProvider(systemLocale: const Locale('en'));
    await reloaded.load();

    expect(reloaded.locale, const Locale('es'));
    expect(reloaded.storedValue, 'es');
  });

  test('clearing the language returns to the system locale', () async {
    final provider = LocaleProvider(systemLocale: const Locale('en'));
    await provider.setLocale(const Locale('es'));
    await provider.setLocale(null);

    expect(provider.locale, isNull);
    expect(provider.storedValue, 'system');
    expect(provider.languageTag, 'en');
    expect(preferences.locale, isNull);

    final reloaded = LocaleProvider(systemLocale: const Locale('es'));
    await reloaded.load();

    expect(reloaded.locale, isNull);
  });

  test('ignores an unsupported persisted value', () async {
    preferences.locale = 'fr';

    final provider = LocaleProvider(systemLocale: const Locale('en'));
    await provider.load();

    expect(provider.locale, isNull);
    expect(provider.storedValue, 'system');
  });

  test('notifies listeners on every language change', () async {
    final provider = LocaleProvider(systemLocale: const Locale('en'));
    var notifications = 0;
    provider.addListener(() => notifications++);

    await provider.setLocale(const Locale('en'));
    await provider.setLocale(const Locale('es'));

    expect(notifications, 2);
  });
}
