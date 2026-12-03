import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/consent_config.dart';
import 'package:app/providers/auth_provider.dart';
import 'package:app/providers/consent_provider.dart';
import 'package:app/ui/widgets/anonymous_login_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class FakeAuthProvider extends AuthProvider {
  bool fail = false;
  int calls = 0;
  Map<String, Object?>? payload;

  @override
  Future<void> loginAnonymously({
    required bool terms,
    required bool privacy,
    required String locale,
  }) async {
    calls++;
    payload = {'terms': terms, 'privacy': privacy, 'locale': locale};
    if (fail) throw Exception('anonymous login failed');
  }
}

class FakeConsentProvider extends ConsentProvider {
  FakeConsentProvider(this.fakeConfig);

  final ConsentConfig? fakeConfig;

  @override
  ConsentConfig? get config => fakeConfig;

  @override
  bool get checking => false;

  @override
  Future<void> load() async {}
}

const configuredConsent = ConsentConfig(
  configured: true,
  terms: ConsentLink(url: 'https://zap.ar/terms', state: 'ok'),
  privacy: ConsentLink(url: 'https://zap.ar/privacy', state: 'ok'),
);

void main() {
  late FakeAuthProvider auth;
  late FakeConsentProvider consent;
  var authenticated = 0;

  setUp(() {
    auth = FakeAuthProvider();
    consent = FakeConsentProvider(configuredConsent);
    authenticated = 0;
  });

  tearDown(() {
    consent.dispose();
  });

  Widget buildApp({Locale locale = const Locale('en')}) {
    return MultiProvider(
      providers: [
        Provider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ConsentProvider>.value(value: consent),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: AnonymousLoginButton(
              onAuthenticated: () => authenticated++,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openDialog(WidgetTester tester, {Locale? locale}) async {
    await tester.pumpWidget(buildApp(locale: locale ?? const Locale('en')));
    await tester.tap(find.byKey(const ValueKey('anonymousLoginButton')));
    await tester.pumpAndSettle();
  }

  ElevatedButton continueButton(WidgetTester tester) =>
      tester.widget<ElevatedButton>(
        find.byKey(const ValueKey('anonymousContinueButton')),
      );

  testWidgets('continue needs both checkboxes', (tester) async {
    await openDialog(tester);

    expect(find.text('https://zap.ar/terms'), findsOneWidget);
    expect(find.text('https://zap.ar/privacy'), findsOneWidget);
    expect(continueButton(tester).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('anonymousTermsCheckbox')));
    await tester.pump();
    expect(continueButton(tester).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('anonymousPrivacyCheckbox')));
    await tester.pump();
    expect(continueButton(tester).onPressed, isNotNull);
  });

  testWidgets('creates the session with the local locale and navigates',
      (tester) async {
    await openDialog(tester, locale: const Locale('es'));

    await tester.tap(find.byKey(const ValueKey('anonymousTermsCheckbox')));
    await tester.tap(find.byKey(const ValueKey('anonymousPrivacyCheckbox')));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('anonymousContinueButton')));
    await tester.pumpAndSettle();

    expect(auth.calls, 1);
    expect(auth.payload, {
      'terms': true,
      'privacy': true,
      'locale': 'es',
    });
    expect(authenticated, 1);
  });

  testWidgets('a failed session keeps the dialog and shows the error',
      (tester) async {
    auth.fail = true;
    await openDialog(tester);

    await tester.tap(find.byKey(const ValueKey('anonymousTermsCheckbox')));
    await tester.tap(find.byKey(const ValueKey('anonymousPrivacyCheckbox')));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('anonymousContinueButton')));
    await tester.pumpAndSettle();

    expect(auth.calls, 1);
    expect(authenticated, 0);
    expect(
      find.text(
        "We couldn't start the session. Check your connection and try again.",
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('anonymousContinueButton')), findsOneWidget);
  });

  testWidgets('unusable links disable continuation and show a warning',
      (tester) async {
    consent = FakeConsentProvider(
      const ConsentConfig(
        configured: true,
        terms: ConsentLink(state: 'missing'),
        privacy: ConsentLink(url: 'https://zap.ar/privacy', state: 'ok'),
      ),
    );

    await openDialog(tester);

    await tester.tap(find.byKey(const ValueKey('anonymousTermsCheckbox')));
    await tester.tap(find.byKey(const ValueKey('anonymousPrivacyCheckbox')));
    await tester.pump();

    expect(continueButton(tester).onPressed, isNull);
    expect(find.text('This document is not available yet.'), findsWidgets);
  });

  testWidgets('an unavailable configuration disables the form', (tester) async {
    consent = FakeConsentProvider(null);

    await openDialog(tester);

    expect(find.byKey(const ValueKey('anonymousTermsCheckbox')), findsNothing);
    expect(continueButton(tester).onPressed, isNull);
    expect(find.text('This document is not available yet.'), findsOneWidget);
  });
}
