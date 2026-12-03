import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/google_sign_in.dart';
import 'package:app/models/user.dart';
import 'package:app/providers/auth_provider.dart';
import 'package:app/services/google_sign_in_service.dart';
import 'package:app/ui/widgets/google_sign_in_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../helpers/api_test_setup.dart';

class _FakeGoogleSignInService extends GoogleSignInService {
  _FakeGoogleSignInService({
    this.configured = true,
    this.supported = true,
    this.token = 'id-token',
  }) : super(clientId: 'fake');

  final bool configured;
  final bool supported;
  final String? token;

  @override
  bool get isConfigured => configured;

  @override
  bool get isSupported => supported;

  @override
  Future<String?> getIdToken() async => token;

  @override
  Future<void> signOut() async {}
}

class _FakeAuthProvider extends AuthProvider {
  _FakeAuthProvider({required this.service, required this.result})
    : super(googleSignInService: service);

  final _FakeGoogleSignInService service;
  GoogleSignInResult result;
  Object? error;
  int signInCalls = 0;
  int consentCalls = 0;
  String? lastIdToken;
  bool? sentTerms;
  bool? sentPrivacy;

  @override
  GoogleSignInService get googleSignInService => service;

  @override
  Future<GoogleSignInResult> signInWithGoogle({required String idToken}) async {
    signInCalls++;
    lastIdToken = idToken;
    if (error != null) throw error!;
    return result;
  }

  @override
  Future<GoogleSignInResult> completeGoogleConsent({
    required String idToken,
    required bool terms,
    required bool privacy,
  }) async {
    consentCalls++;
    lastIdToken = idToken;
    sentTerms = terms;
    sentPrivacy = privacy;
    if (error != null) throw error!;
    return const GoogleSignInSuccess(requiresProfileFetch: true);
  }

  @override
  Future<User?> tryGetAuthUser() async => null;
}

void main() {
  late _FakeGoogleSignInService service;
  late _FakeAuthProvider auth;
  var authenticated = 0;

  setUpAll(() async => await initApiTestEnvironment());

  setUp(() {
    authenticated = 0;
    service = _FakeGoogleSignInService();
    auth = _FakeAuthProvider(
      service: service,
      result: const GoogleSignInSuccess(requiresProfileFetch: true),
    );
  });

  Widget buildApp({String? host}) {
    return Provider<AuthProvider>.value(
      value: auth,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: GoogleSignInButton(
              host: host,
              onAuthenticated: () => authenticated++,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('stays hidden when the client id is not configured', (
    tester,
  ) async {
    service = _FakeGoogleSignInService(configured: false);
    auth = _FakeAuthProvider(
      service: service,
      result: const GoogleSignInSuccess(requiresProfileFetch: true),
    );

    await tester.pumpWidget(buildApp());

    expect(find.byKey(const ValueKey('googleSignInButton')), findsNothing);
  });

  testWidgets('stays hidden outside Android', (tester) async {
    service = _FakeGoogleSignInService(supported: false);
    auth = _FakeAuthProvider(
      service: service,
      result: const GoogleSignInSuccess(requiresProfileFetch: true),
    );

    await tester.pumpWidget(buildApp());

    expect(find.byKey(const ValueKey('googleSignInButton')), findsNothing);
  });

  testWidgets('a successful sign-in reads the profile and navigates once', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp(host: 'zap.test'));

    await tester.tap(find.byKey(const ValueKey('googleSignInButton')));
    await tester.pumpAndSettle();

    expect(auth.signInCalls, 1);
    expect(auth.lastIdToken, 'id-token');
    expect(authenticated, 1);
  });

  testWidgets('a cancelled flow shows no error', (tester) async {
    service = _FakeGoogleSignInService(token: null);
    auth = _FakeAuthProvider(
      service: service,
      result: const GoogleSignInSuccess(requiresProfileFetch: true),
    );

    await tester.pumpWidget(buildApp());

    await tester.tap(find.byKey(const ValueKey('googleSignInButton')));
    await tester.pumpAndSettle();

    expect(auth.signInCalls, 0);
    expect(authenticated, 0);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('consent needs both checkboxes and completes the sign-in', (
    tester,
  ) async {
    auth = _FakeAuthProvider(
      service: service,
      result: const GoogleSignInConsentRequired(
        idToken: 'id-token',
        ssoUser: SsoUser(
          provider: 'Google',
          id: 'google-1',
          email: 'user@example.com',
          name: 'User',
        ),
        legalUrls: LegalUrls(termsUrl: '/terms', privacyUrl: '/privacy'),
      ),
    );

    await tester.pumpWidget(buildApp(host: 'zap.ar'));

    await tester.tap(find.byKey(const ValueKey('googleSignInButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('User'), findsOneWidget);
    expect(find.text('user@example.com'), findsOneWidget);
    expect(find.text('https://zap.ar/terms'), findsOneWidget);
    expect(find.text('https://zap.ar/privacy'), findsOneWidget);

    ElevatedButton continueButton() => tester.widget<ElevatedButton>(
      find.byKey(const ValueKey('googleConsentContinueButton')),
    );

    expect(continueButton().onPressed, isNull);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('googleConsentTermsCheckbox')),
        matching: find.byType(Checkbox),
      ),
    );
    await tester.pump();
    expect(continueButton().onPressed, isNull);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('googleConsentPrivacyCheckbox')),
        matching: find.byType(Checkbox),
      ),
    );
    await tester.pump();
    expect(continueButton().onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey('googleConsentContinueButton')));
    await tester.pumpAndSettle();

    expect(auth.consentCalls, 1);
    expect(auth.lastIdToken, 'id-token');
    expect(auth.sentTerms, isTrue);
    expect(auth.sentPrivacy, isTrue);
    expect(authenticated, 1);
  });

  testWidgets('a Google error keeps the login usable', (tester) async {
    auth = _FakeAuthProvider(
      service: service,
      result: const GoogleSignInSuccess(requiresProfileFetch: true),
    )..error = Exception('network');

    await tester.pumpWidget(buildApp());

    await tester.tap(find.byKey(const ValueKey('googleSignInButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(authenticated, 0);
    expect(
      find.text(
        "We couldn't sign in with Google. Check your connection and try again.",
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('googleSignInButton')), findsOneWidget);
  });
}
