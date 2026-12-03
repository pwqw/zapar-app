import 'package:app/constants/constants.dart';
import 'package:app/utils/full_width_slider_track_shape.dart';
import 'package:app/utils/platform_compat.dart';
import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

ThemeData themeData(BuildContext context) {
  return ThemeData(
    splashColor: AppColors.highlightAccent,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.highlight,
      onPrimary: AppColors.onHighlight,
      secondary: AppColors.highlightAccent,
      onSecondary: AppColors.white,
      error: AppColors.danger,
      onError: AppColors.white,
      surface: AppColors.background,
      onSurface: AppColors.text,
      outline: AppColors.outline,
    ),
    appBarTheme: const AppBarThemeData(
      backgroundColor: Colors.transparent,
      foregroundColor: AppColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: TextStyle(color: AppColors.text),
      actionTextColor: AppColors.highlight,
      behavior: SnackBarBehavior.floating,
    ),
    cupertinoOverrideTheme: const CupertinoThemeData(
      brightness: Brightness.dark,
      primaryColor: AppColors.highlight,
      barBackgroundColor: AppColors.background,
      scaffoldBackgroundColor: AppColors.background,
    ),
    dividerTheme: const DividerThemeData(
      color: Colors.white12,
      space: 0,
      thickness: .5,
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: AppColors.text,
      unselectedLabelColor: Colors.white54,
      indicatorColor: AppColors.highlight,
      dividerColor: Colors.white12,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      shape: isIOSPlatform
          ? SmoothRectangleBorder(
              borderRadius: SmoothBorderRadius(
                cornerRadius: 32,
                cornerSmoothing: .5,
              ),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
    ),
    popupMenuTheme: PopupMenuThemeData(
      shadowColor: Colors.transparent,
      elevation: 0,
      color: AppColors.surface,
      shape: SmoothRectangleBorder(
        borderRadius: SmoothBorderRadius(
          cornerRadius: 8,
          cornerSmoothing: .5,
        ),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: AppColors.highlight,
      inactiveTrackColor: Colors.white30,
      thumbColor: AppColors.highlight,
      trackHeight: 3,
      overlayColor: AppColors.highlight.withValues(alpha: .2),
      trackShape: FullWidthSliderTrackShape(),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
    ),

    /// Text with a color that contrasts with the card and canvas colors.
    textTheme: Theme.of(context)
        .textTheme
        .copyWith(
          displayLarge: const TextStyle(
            fontWeight: FontWeight.w100,
            fontSize: 96,
          ),
          displayMedium: const TextStyle(
            fontWeight: FontWeight.w100,
            fontSize: 60,
          ),
          displaySmall: const TextStyle(
            fontWeight: FontWeight.w400,
            fontSize: 48,
          ),
          headlineMedium: const TextStyle(
            fontWeight: FontWeight.w400,
            fontSize: 34,
          ),
          headlineSmall: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 24,
          ),
          titleLarge: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 20,
          ),
          titleMedium: const TextStyle(
            fontWeight: FontWeight.w400,
            fontSize: 16,
          ),
          titleSmall: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 14,
          ),
          bodyLarge: const TextStyle(
            fontWeight: FontWeight.w400,
            fontSize: 16,
          ),
          bodyMedium: const TextStyle(
            fontWeight: FontWeight.w400,
            fontSize: 14,
            color: AppColors.muted,
          ),
          bodySmall: const TextStyle(
            fontWeight: FontWeight.w400,
            fontSize: 12,
          ),
          labelLarge: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 14,
          ),
          labelSmall: const TextStyle(
            fontWeight: FontWeight.w400,
            fontSize: 10,
          ),
        )
        .apply(
          displayColor: AppColors.text,
          bodyColor: AppColors.text,
        ),

    // The default theme for ElevatedButton widgets.
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            side: BorderSide.none,
            borderRadius: AppDimensions.inputBorderRadius,
          ),
        ),
        textStyle: WidgetStateProperty.all(
          const TextStyle(
            fontSize: 16.0,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: WidgetStateProperty.all(AppColors.highlight),
        foregroundColor: WidgetStateProperty.all(AppColors.onHighlight),
        overlayColor: WidgetStateProperty.all(AppColors.highlightAccent),
        elevation: WidgetStateProperty.all(0),
        padding: WidgetStateProperty.all(AppDimensions.inputPadding),
      ),
    ),

    // The default theme for OutlinedButton widgets.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        side: const BorderSide(color: AppColors.outline),
        textStyle: const TextStyle(
          fontSize: 16.0,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.inputBorderRadius,
        ),
        padding: AppDimensions.inputPadding,
      ),
    ),
    inputDecorationTheme: Theme.of(context).inputDecorationTheme.copyWith(
          labelStyle: const TextStyle(color: AppColors.text),
          hintStyle: const TextStyle(color: AppColors.muted),
          contentPadding: AppDimensions.inputPadding,
          enabledBorder: OutlineInputBorder(
            borderSide: const BorderSide(color: Colors.transparent),
            borderRadius: AppDimensions.inputBorderRadius,
          ),
          fillColor: AppColors.surface,
          filled: true,
          focusedBorder: OutlineInputBorder(
            borderSide: const BorderSide(color: AppColors.highlightAccent),
            borderRadius: AppDimensions.inputBorderRadius,
          ),
          errorBorder: OutlineInputBorder(
            borderSide: const BorderSide(color: AppColors.danger),
            borderRadius: AppDimensions.inputBorderRadius,
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderSide: const BorderSide(color: AppColors.danger),
            borderRadius: AppDimensions.inputBorderRadius,
          ),
        ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(
          fontSize: 16.0,
          fontWeight: FontWeight.w500,
        ),
        foregroundColor: AppColors.highlight,
        shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.inputBorderRadius,
        ),
        padding: AppDimensions.inputPadding,
      ),
    ),

    cardTheme: CardThemeData(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      elevation: 0,
      color: Colors.transparent,
      margin: const EdgeInsets.all(0),
    ),
  );
}
