import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/welcome_message.dart';
import 'package:app/services/log_service.dart';
import 'package:app/ui/widgets/welcome_message_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final baseUri = Uri.parse('https://zap.ar');

  Widget wrap(Widget child) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );
  }

  testWidgets('an empty message renders nothing', (tester) async {
    await tester.pumpWidget(
      wrap(const WelcomeMessageView(message: WelcomeMessage.empty)),
    );

    expect(find.byType(Html), findsNothing);
  });

  testWidgets('the greeting carries the welcome label for assistive tech', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      wrap(
        WelcomeMessageView(
          message: const WelcomeMessage(body: '<p>Hola</p>'),
          baseUri: baseUri,
        ),
      ),
    );

    try {
      final l10n = AppLocalizations.of(
        tester.element(find.byType(WelcomeMessageView)),
      );
      final node = tester.getSemantics(find.byType(WelcomeMessageView));
      expect(node.getSemanticsData().label, contains(l10n.welcomeMessageLabel));
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a populated message renders the substituted body', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        WelcomeMessageView(
          message: const WelcomeMessage(
            body: '<p>Hola {Zapar}</p>',
            variables: [WelcomeVariable(name: 'Zapar')],
          ),
          baseUri: baseUri,
        ),
      ),
    );

    final html = tester.widget<Html>(find.byType(Html));
    expect(html.data, contains('Hola Zapar'));
    expect(html.data, isNot(contains('{Zapar}')));
  });

  testWidgets('a link tap reaches the injected launcher', (tester) async {
    final opened = <Uri>[];

    await tester.pumpWidget(
      wrap(
        WelcomeMessageView(
          message: const WelcomeMessage(
            body: '<p>Ir a {Sitio}</p>',
            variables: [
              WelcomeVariable(name: 'Sitio', url: 'https://zap.ar/artists/1'),
            ],
          ),
          baseUri: baseUri,
          launcher: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      ),
    );

    final html = tester.widget<Html>(find.byType(Html));
    html.onLinkTap!('https://zap.ar/artists/1', const {}, null);
    await tester.pump();

    expect(opened, [Uri.parse('https://zap.ar/artists/1')]);
  });

  test('variables become links or plain text', () {
    final html = WelcomeMessageView.renderBody(
      const WelcomeMessage(
        body: '<p>Hola {Zapar}, visitá {Sitio}, {unknown}</p>',
        variables: [
          WelcomeVariable(name: 'Zapar'),
          WelcomeVariable(name: 'Sitio', url: 'https://zap.ar/artists/1'),
        ],
      ),
      baseUri: baseUri,
    );

    expect(html, contains('Hola Zapar, visitá'));
    expect(html, contains('<a href="https://zap.ar/artists/1">Sitio</a>'));
    expect(html, contains('{unknown}'));
  });

  test('names and urls are escaped before entering the html', () {
    final html = WelcomeMessageView.renderBody(
      const WelcomeMessage(
        body: '{A & B}',
        variables: [
          WelcomeVariable(name: 'A & B', url: 'https://zap.ar/a?x=1&y=2'),
        ],
      ),
      baseUri: baseUri,
    );

    expect(html, contains('>A &amp; B</a>'));
    expect(html, contains('href="https://zap.ar/a?x=1&amp;y=2"'));
  });

  test('an internal path resolves against the host', () {
    expect(
      WelcomeMessageView.resolveLink('/artists/1', baseUri: baseUri),
      Uri.parse('https://zap.ar/artists/1'),
    );
  });

  test('an internal variable target becomes an absolute link', () {
    final html = WelcomeMessageView.renderBody(
      const WelcomeMessage(
        body: 'Ir a {Sitio}',
        variables: [WelcomeVariable(name: 'Sitio', url: '/artists/1')],
      ),
      baseUri: baseUri,
    );

    expect(html, contains('<a href="https://zap.ar/artists/1">Sitio</a>'));
  });

  test('an unsafe variable target renders as plain text', () {
    final html = WelcomeMessageView.renderBody(
      const WelcomeMessage(
        body: 'Ir a {Sitio}',
        variables: [WelcomeVariable(name: 'Sitio', url: 'javascript:alert(1)')],
      ),
      baseUri: baseUri,
    );

    expect(html, 'Ir a Sitio');
  });

  test('mailto is only accepted for body links, not variable targets', () {
    expect(
      WelcomeMessageView.resolveLink(
        'mailto:hola@zap.ar',
        baseUri: baseUri,
        allowMailto: true,
      ),
      Uri.parse('mailto:hola@zap.ar'),
    );
    expect(
      WelcomeMessageView.resolveLink('mailto:hola@zap.ar', baseUri: baseUri),
      isNull,
    );
  });

  test('an email link opens through the launcher', () async {
    final opened = <Uri>[];

    final result = await WelcomeMessageView.openLink(
      'mailto:hola@zap.ar',
      baseUri: baseUri,
      launcher: (uri) async {
        opened.add(uri);
        return true;
      },
    );

    expect(result, isTrue);
    expect(opened, [Uri.parse('mailto:hola@zap.ar')]);
  });

  test('unsafe and relative links are discarded', () {
    for (final url in [
      'javascript:alert(1)',
      'data:text/html,hola',
      'file:///etc/passwd',
      '//evil.example/x',
      'artists/1',
      'https://user:pass@zap.ar/x',
      '',
      null,
    ]) {
      expect(
        WelcomeMessageView.resolveLink(url, baseUri: baseUri),
        isNull,
        reason: '$url should not resolve',
      );
    }
  });

  test('an external link opens through the launcher', () async {
    final opened = <Uri>[];

    final result = await WelcomeMessageView.openLink(
      'https://zap.ar/artists/1',
      baseUri: baseUri,
      launcher: (uri) async {
        opened.add(uri);
        return true;
      },
    );

    expect(result, isTrue);
    expect(opened, [Uri.parse('https://zap.ar/artists/1')]);
  });

  test('an unsafe link never reaches the launcher', () async {
    var called = false;

    final result = await WelcomeMessageView.openLink(
      'javascript:alert(1)',
      baseUri: baseUri,
      launcher: (_) async {
        called = true;
        return true;
      },
    );

    expect(result, isFalse);
    expect(called, isFalse);
  });

  test('a launcher that returns false does not throw', () async {
    final result = await WelcomeMessageView.openLink(
      '/artists/1',
      baseUri: baseUri,
      launcher: (_) async => false,
    );

    expect(result, isFalse);
  });

  test('a failing launcher is logged without the link', () async {
    final before = LogService.instance.entries.length;

    final result = await WelcomeMessageView.openLink(
      'https://zap.ar/artists/1?token=secret',
      baseUri: baseUri,
      launcher: (_) async =>
          throw Exception('https://zap.ar/artists/1?token=secret'),
    );

    expect(result, isFalse);

    final logged = LogService.instance.entries.skip(before);
    expect(
      logged.any(
        (entry) =>
            entry.message.contains('token=secret') ||
            (entry.error ?? '').contains('token=secret'),
      ),
      isFalse,
    );
  });
}
