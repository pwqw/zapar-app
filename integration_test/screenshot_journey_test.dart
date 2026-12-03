import 'package:app/main.dart' as app;
import 'package:app/ui/screens/consent_screen.dart';
import 'package:app/ui/screens/now_playing.dart';
import 'package:app/ui/screens/radio_stations.dart';
import 'package:app/ui/widgets/playable_row.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const bool _screenshotMode = bool.fromEnvironment('SCREENSHOT_MODE');
const bool _withBackend = bool.fromEnvironment(
  'SCREENSHOT_WITH_BACKEND',
  defaultValue: true,
);
const String _host = String.fromEnvironment('KOEL_HOST');
const String _email = String.fromEnvironment('KOEL_EMAIL');
const String _password = String.fromEnvironment('KOEL_PASSWORD');

const ValueKey<String> _loginHostKey = ValueKey('login-host');
const ValueKey<String> _loginEmailKey = ValueKey('login-email');
const ValueKey<String> _loginPasswordKey = ValueKey('login-password');
const ValueKey<String> _loginSubmitKey = ValueKey('login-submit');
const ValueKey<String> _homeTabKey = ValueKey('tab-home');
const ValueKey<String> _libraryTabKey = ValueKey('tab-library');
const ValueKey<String> _librarySongsKey = ValueKey('library-songs');
const ValueKey<String> _libraryRadioKey = ValueKey('library-radio');
const ValueKey<String> _miniPlayerKey = ValueKey('mini-player');
const ValueKey<String> _consentTermsKey = ValueKey('consentTermsCheckbox');
const ValueKey<String> _consentPrivacyKey = ValueKey('consentPrivacyCheckbox');
const ValueKey<String> _consentAcceptKey = ValueKey('consent-accept');

late final IntegrationTestWidgetsFlutterBinding _binding;

void main() {
  _binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  if (!_screenshotMode) {
    test(
      'screenshot journey',
      () {},
      skip: 'Set SCREENSHOT_MODE=true to run the screenshot journey.',
    );
    return;
  }

  testWidgets(
    'captures login, consent, home, library, radio and player',
    (tester) async {
      await app.main();
      await tester.pump();

      if (defaultTargetPlatform == TargetPlatform.android) {
        await _binding.convertFlutterSurfaceToImage();
        await _settle(tester);
      }

      await _pumpUntilAny(
        tester,
        [
          find.byKey(_loginHostKey),
          find.byKey(_homeTabKey),
          find.byType(ConsentScreen),
        ],
        timeout: const Duration(seconds: 90),
      );

      if (find.byKey(_loginHostKey).evaluate().isNotEmpty) {
        await _capture(tester, '01-login');

        if (!_withBackend || !_hasCredentials) {
          return;
        }

        await _signIn(tester);
      }

      if (find.byType(ConsentScreen).evaluate().isNotEmpty) {
        await _capture(tester, '06-consent');
        await _acceptConsentIfPossible(tester);
      }

      if (find.byKey(_homeTabKey).evaluate().isEmpty) {
        await _pumpUntil(
          tester,
          find.byKey(_homeTabKey),
          timeout: const Duration(seconds: 90),
        );
      }

      if (find.byKey(_homeTabKey).evaluate().isNotEmpty) {
        await tester.pump(const Duration(seconds: 4));
        await _capture(tester, '02-home');
      }

      if (find.byKey(_libraryTabKey).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(_libraryTabKey));
        await _settle(tester);
        await tester.pump(const Duration(seconds: 2));
      }

      if (find.byKey(_librarySongsKey).evaluate().isNotEmpty ||
          find.byKey(_libraryRadioKey).evaluate().isNotEmpty) {
        await _capture(tester, '03-library');
      }

      final radioItem = find.byKey(_libraryRadioKey);
      await _scrollUntilFound(tester, radioItem);

      if (radioItem.evaluate().isNotEmpty) {
        await tester.ensureVisible(radioItem);
        await tester.tap(radioItem);
        await _pumpUntil(
          tester,
          find.byType(RadioStationsScreen),
          timeout: const Duration(seconds: 30),
        );

        if (find.byType(RadioStationsScreen).evaluate().isNotEmpty) {
          await tester.pump(const Duration(seconds: 3));
          await _capture(tester, '05-radio');
          await _goBack(tester);
        }
      }

      final songsItem = find.byKey(_librarySongsKey);
      await _scrollUntilFound(tester, songsItem, delta: 300);

      if (songsItem.evaluate().isNotEmpty) {
        await tester.ensureVisible(songsItem);
        await tester.tap(songsItem);
        await _pumpUntil(
          tester,
          find.byType(PlayableRow),
          timeout: const Duration(seconds: 45),
        );

        if (find.byType(PlayableRow).evaluate().isNotEmpty) {
          await tester.tap(find.byType(PlayableRow).first);
          await _pumpUntil(
            tester,
            find.byKey(_miniPlayerKey),
            timeout: const Duration(seconds: 30),
          );

          if (find.byKey(_miniPlayerKey).evaluate().isNotEmpty) {
            await tester.tap(find.byKey(_miniPlayerKey).first);
            await _pumpUntil(
              tester,
              find.byType(NowPlayingScreen),
              timeout: const Duration(seconds: 20),
            );
          }
        }

        await _capture(tester, '04-player');
      }
    },
    timeout: const Timeout(Duration(minutes: 15)),
  );
}

bool get _hasCredentials =>
    _host.isNotEmpty && _email.isNotEmpty && _password.isNotEmpty;

Future<void> _signIn(WidgetTester tester) async {
  final host = find.byKey(_loginHostKey);
  final email = find.byKey(_loginEmailKey);
  final password = find.byKey(_loginPasswordKey);
  final submit = find.byKey(_loginSubmitKey);

  if (host.evaluate().isEmpty ||
      email.evaluate().isEmpty ||
      password.evaluate().isEmpty ||
      submit.evaluate().isEmpty) {
    return;
  }

  await tester.enterText(host, _host);
  await tester.enterText(email, _email);
  await tester.enterText(password, _password);
  await tester.pump();

  await tester.ensureVisible(submit);
  await tester.tap(submit);
  await tester.pump();

  await _pumpUntilAny(
    tester,
    [find.byKey(_homeTabKey), find.byType(ConsentScreen)],
    timeout: const Duration(seconds: 90),
  );
}

Future<void> _acceptConsentIfPossible(WidgetTester tester) async {
  final terms = find.byKey(_consentTermsKey);
  final privacy = find.byKey(_consentPrivacyKey);

  if (terms.evaluate().isEmpty) {
    await _pumpUntil(tester, terms, timeout: const Duration(seconds: 15));
  }

  if (terms.evaluate().isEmpty || privacy.evaluate().isEmpty) return;
  if (tester.widget<CheckboxListTile>(terms).onChanged == null ||
      tester.widget<CheckboxListTile>(privacy).onChanged == null) {
    return;
  }

  await tester.ensureVisible(terms);
  await tester.tap(terms);
  await tester.ensureVisible(privacy);
  await tester.tap(privacy);
  await tester.pump();

  final accept = find.byKey(_consentAcceptKey);
  if (accept.evaluate().isEmpty) return;
  if (tester.widget<ElevatedButton>(accept).onPressed == null) return;

  await tester.ensureVisible(accept);
  await tester.tap(accept);
  await tester.pump();

  await _pumpUntil(
    tester,
    find.byKey(_homeTabKey),
    timeout: const Duration(seconds: 90),
  );
}

Future<void> _scrollUntilFound(
  WidgetTester tester,
  Finder finder, {
  double delta = -300,
  int maxAttempts = 20,
}) async {
  for (var attempt = 0; attempt < maxAttempts; attempt++) {
    if (finder.evaluate().isNotEmpty) return;

    final scrollView = find.byType(CustomScrollView);
    if (scrollView.evaluate().isEmpty) return;

    await tester.drag(scrollView.first, Offset(0, delta));
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _goBack(WidgetTester tester) async {
  final back = find.byType(CupertinoNavigationBarBackButton);

  if (back.evaluate().isNotEmpty) {
    await tester.tap(back.first);
    await _settle(tester);
    return;
  }

  try {
    await tester.pageBack();
    await _settle(tester);
  } catch (_) {
    await tester.pump();
  }
}

Future<void> _capture(WidgetTester tester, String name) async {
  await _settle(tester);
  await _binding.takeScreenshot(name);
}

Future<void> _settle(WidgetTester tester) async {
  try {
    await tester.pumpAndSettle(
      const Duration(milliseconds: 150),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );
  } on FlutterError {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<void> _pumpUntil(
  WidgetTester tester,
  Finder finder, {
  required Duration timeout,
}) {
  return _pumpUntilAny(tester, [finder], timeout: timeout);
}

Future<void> _pumpUntilAny(
  WidgetTester tester,
  List<Finder> finders, {
  required Duration timeout,
}) async {
  final deadline = DateTime.now().add(timeout);

  while (DateTime.now().isBefore(deadline)) {
    for (final finder in finders) {
      if (finder.evaluate().isNotEmpty) return;
    }

    await tester.pump(const Duration(milliseconds: 250));
  }
}
