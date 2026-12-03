import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/models/user.dart';
import 'package:app/providers/auth_provider.dart';
import 'package:app/ui/widgets/profile_avatar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  late AuthProvider auth;

  setUp(() {
    auth = AuthProvider();
  });

  Widget buildApp() {
    return Provider<AuthProvider>.value(
      value: auth,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: Center(child: ProfileAvatar()),
        ),
      ),
    );
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.pumpWidget(buildApp());
    await tester.tap(find.byIcon(CupertinoIcons.person_alt_circle));
    await tester.pumpAndSettle();
  }

  testWidgets('an anonymous session only offers creating an account',
      (tester) async {
    auth.setAuthUser(
      User(id: 1, name: 'strange being', email: '', isAnonymous: true),
    );

    await openMenu(tester);

    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Log out'), findsNothing);
    expect(find.text('Clear downloads'), findsNothing);
  });

  testWidgets('a normal session keeps the logout menu', (tester) async {
    auth.setAuthUser(User(id: 1, name: 'A user', email: 'user@zap.ar'));

    await openMenu(tester);

    expect(find.text('Log out'), findsOneWidget);
    expect(find.text('Clear downloads'), findsOneWidget);
    expect(find.text('Create account'), findsNothing);
  });
}
