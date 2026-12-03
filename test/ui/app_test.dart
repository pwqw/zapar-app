import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/ui/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget harness(Locale locale) {
    return MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => Text(AppLocalizations.of(context).tabLibrary),
        ),
      ),
    );
  }

  testWidgets('renders Spanish when the app locale is Spanish', (tester) async {
    await tester.pumpWidget(harness(const Locale('es')));
    await tester.pumpAndSettle();

    expect(find.text('Biblioteca'), findsOneWidget);
    expect(find.text('Library'), findsNothing);
  });

  testWidgets('renders English for an English locale', (tester) async {
    await tester.pumpWidget(harness(const Locale('en')));
    await tester.pumpAndSettle();

    expect(find.text('Library'), findsOneWidget);
  });

  test('resolves Spanish for any Spanish region', () {
    expect(
      resolveAppLocale(
        const Locale('es', 'AR'),
        AppLocalizations.supportedLocales,
      ),
      const Locale('es'),
    );
  });

  test('resolves English for every unsupported language', () {
    expect(
      resolveAppLocale(const Locale('fr'), AppLocalizations.supportedLocales),
      const Locale('en'),
    );
    expect(
      resolveAppLocale(
        const Locale('pt', 'BR'),
        AppLocalizations.supportedLocales,
      ),
      const Locale('en'),
    );
  });
}
