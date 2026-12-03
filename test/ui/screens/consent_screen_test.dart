import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/consent_config.dart';
import 'package:app/models/consent_status.dart';
import 'package:app/providers/consent_provider.dart';
import 'package:app/ui/screens/consent_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class FakeConsentProvider extends ConsentProvider {
  FakeConsentProvider({
    required this.fakeConfig,
    this.fakeStatus = const ConsentStatus(pending: true),
    this.acceptResult = true,
  });

  final ConsentConfig fakeConfig;
  final ConsentStatus fakeStatus;
  final bool acceptResult;
  int acceptCalls = 0;

  @override
  ConsentConfig? get config => fakeConfig;

  @override
  ConsentStatus? get status => fakeStatus;

  @override
  bool get checking => false;

  @override
  String? get error => null;

  @override
  Future<void> load() async {}

  @override
  Future<bool> accept() async {
    acceptCalls++;
    return acceptResult;
  }
}

const configuredConsent = ConsentConfig(
  configured: true,
  version: '1',
  fingerprint: 'fp',
  terms: ConsentLink(url: 'https://zap.ar/terms', state: 'ok'),
  privacy: ConsentLink(url: 'https://zap.ar/privacy', state: 'ok'),
);

void main() {
  late FakeConsentProvider provider;

  Widget buildApp() => ChangeNotifierProvider<ConsentProvider>.value(
        value: provider,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ConsentScreen(),
                    ),
                  ),
                  child: const Text('Open consent'),
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> openConsent(WidgetTester tester) async {
    await tester.pumpWidget(buildApp());
    await tester.tap(find.text('Open consent'));
    await tester.pumpAndSettle();
  }

  testWidgets('the accept button needs both checkboxes', (tester) async {
    provider = FakeConsentProvider(fakeConfig: configuredConsent);
    addTearDown(provider.dispose);

    await openConsent(tester);

    ElevatedButton button() =>
        tester.widget<ElevatedButton>(find.byType(ElevatedButton));

    expect(button().onPressed, isNull);
    expect(find.text('https://zap.ar/terms'), findsOneWidget);
    expect(find.text('https://zap.ar/privacy'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('consentTermsCheckbox')));
    await tester.pump();
    expect(button().onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('consentPrivacyCheckbox')));
    await tester.pump();
    expect(button().onPressed, isNotNull);
  });

  testWidgets('accepting calls the provider and leaves the gate',
      (tester) async {
    provider = FakeConsentProvider(fakeConfig: configuredConsent);
    addTearDown(provider.dispose);

    await openConsent(tester);

    await tester.tap(find.byKey(const ValueKey('consentTermsCheckbox')));
    await tester.tap(find.byKey(const ValueKey('consentPrivacyCheckbox')));
    await tester.pump();

    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();

    expect(provider.acceptCalls, 1);
    expect(find.text('Open consent'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('an unusable link disables acceptance and shows a warning',
      (tester) async {
    provider = FakeConsentProvider(
      fakeConfig: const ConsentConfig(
        configured: true,
        terms: ConsentLink(state: 'missing'),
        privacy: ConsentLink(url: 'https://zap.ar/privacy', state: 'ok'),
      ),
    );
    addTearDown(provider.dispose);

    await openConsent(tester);

    await tester.tap(find.byKey(const ValueKey('consentTermsCheckbox')));
    await tester.tap(find.byKey(const ValueKey('consentPrivacyCheckbox')));
    await tester.pump();

    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    expect(button.onPressed, isNull);
    expect(find.text('This document is not available yet.'), findsOneWidget);
  });

  testWidgets('an unconfigured server disables the form', (tester) async {
    provider = FakeConsentProvider(
      fakeConfig: const ConsentConfig(configured: false),
    );
    addTearDown(provider.dispose);

    await openConsent(tester);

    final checkbox = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('consentTermsCheckbox')),
    );
    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));

    expect(checkbox.onChanged, isNull);
    expect(button.onPressed, isNull);
    expect(
      find.text(
        'The server has not configured the legal documents. '
        'You cannot accept them right now.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a failed acceptance shows the error and retry', (tester) async {
    provider = FakeConsentProvider(
      fakeConfig: configuredConsent,
      acceptResult: false,
    );
    addTearDown(provider.dispose);

    await openConsent(tester);

    await tester.tap(find.byKey(const ValueKey('consentTermsCheckbox')));
    await tester.tap(find.byKey(const ValueKey('consentPrivacyCheckbox')));
    await tester.pump();

    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();

    expect(provider.acceptCalls, 1);
    expect(
      find.text(
        "We couldn't load or save your consent. "
        'Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
  });
}
