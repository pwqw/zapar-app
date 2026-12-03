import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/services/log_service.dart';
import 'package:app/ui/screens/log_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => LogService.instance.resetForTesting());
  tearDown(() => LogService.instance.resetForTesting());

  Widget buildApp() => MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const LogScreen(),
      );

  testWidgets('shows the empty state', (tester) async {
    await tester.pumpWidget(buildApp());

    expect(find.text('No log entries yet.'), findsOneWidget);
  });

  testWidgets('renders an entry with its level and error', (tester) async {
    LogService.instance.error('API request failed', error: Exception('boom'));

    await tester.pumpWidget(buildApp());

    expect(find.text('ERROR'), findsOneWidget);
    expect(find.text('API request failed'), findsOneWidget);
    expect(find.textContaining('boom'), findsOneWidget);
  });

  testWidgets('clears the log after confirmation', (tester) async {
    LogService.instance.info('Hello');

    await tester.pumpWidget(buildApp());
    expect(find.text('Hello'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    expect(find.text('No log entries yet.'), findsOneWidget);
    expect(LogService.instance.entries, isEmpty);
  });
}
