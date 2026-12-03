import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/providers/locale_provider.dart';
import 'package:app/ui/widgets/language_button.dart';
import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../helpers/api_test_setup.dart';

void main() {
  setUpAll(initApiTestEnvironment);

  setUp(() => preferences.locale = null);

  tearDown(() => preferences.locale = null);

  Widget buildApp(LocaleProvider provider) {
    return ChangeNotifierProvider<LocaleProvider>.value(
      value: provider,
      child: Builder(
        builder: (context) {
          final active = context.watch<LocaleProvider>();

          return MaterialApp(
            locale: active.locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              appBar: AppBar(actions: const [LanguageButton()]),
            ),
          );
        },
      ),
    );
  }

  testWidgets('opens the selector and applies English', (tester) async {
    final provider = LocaleProvider(systemLocale: const Locale('es'));
    await tester.pumpWidget(buildApp(provider));

    await tester.tap(find.byKey(const ValueKey('languageButton')));
    await tester.pumpAndSettle();

    expect(find.text('System'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Español'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('languageEnglish')));
    await tester.pumpAndSettle();

    expect(provider.locale, const Locale('en'));
    expect(provider.storedValue, 'en');
    expect(preferences.locale, 'en');
    expect(find.text('English'), findsNothing);
  });

  testWidgets('applies Spanish and re-renders the selector', (tester) async {
    final provider = LocaleProvider(systemLocale: const Locale('en'));
    await tester.pumpWidget(buildApp(provider));

    await tester.tap(find.byKey(const ValueKey('languageButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('languageSpanish')));
    await tester.pumpAndSettle();

    expect(provider.locale, const Locale('es'));
    expect(preferences.locale, 'es');

    await tester.tap(find.byKey(const ValueKey('languageButton')));
    await tester.pumpAndSettle();

    expect(find.text('Idioma'), findsOneWidget);
    expect(find.text('Sistema'), findsOneWidget);
  });

  testWidgets('returns to the system language', (tester) async {
    final provider = LocaleProvider(systemLocale: const Locale('es'));
    await provider.setLocale(const Locale('en'));
    await tester.pumpWidget(buildApp(provider));

    await tester.tap(find.byKey(const ValueKey('languageButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('languageSystem')));
    await tester.pumpAndSettle();

    expect(provider.locale, isNull);
    expect(provider.storedValue, 'system');
    expect(preferences.locale, isNull);
  });
}
