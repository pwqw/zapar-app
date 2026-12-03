import 'package:app/constants/colors.dart';
import 'package:app/ui/theme_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppColors', () {
    test('exposes the Zapar palette', () {
      expect(AppColors.background, const Color(0xFF181818));
      expect(AppColors.black, const Color(0xFF181818));
      expect(AppColors.highlight, const Color(0xFF19D163));
      expect(AppColors.highlightAccent, const Color(0xFF14A84F));
      expect(AppColors.red, const Color(0xFFBF2043));
      expect(AppColors.blue, const Color(0xFF0191F7));
      expect(AppColors.warning, const Color(0xFFC34848));
      expect(AppColors.danger, const Color(0xFFC34848));
    });
  });

  testWidgets('the theme is built on the background and highlight tokens', (
    tester,
  ) async {
    late ThemeData theme;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            theme = themeData(context);
            return const SizedBox();
          },
        ),
      ),
    );

    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(theme.colorScheme.surface, AppColors.background);
    expect(theme.colorScheme.primary, AppColors.highlight);
    expect(theme.colorScheme.secondary, AppColors.highlightAccent);
    expect(theme.colorScheme.error, AppColors.danger);
    expect(
      theme.elevatedButtonTheme.style?.backgroundColor?.resolve(
        <WidgetState>{},
      ),
      AppColors.highlight,
    );
    expect(
      theme.elevatedButtonTheme.style?.foregroundColor?.resolve(
        <WidgetState>{},
      ),
      AppColors.onHighlight,
    );
  });
}
