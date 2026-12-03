import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  static const black = Color(0xFF181818);
  static const white = Color(0xFFFFFFFF);

  static const red = Color(0xFFBF2043);
  static const highlight = Color(0xFF19D163);
  static const highlightAccent = Color(0xFF14A84F);
  static const blue = Color(0xFF0191F7);
  static const warning = Color(0xFFC34848);
  static const danger = Color(0xFFC34848);

  static const text = Color.fromRGBO(255, 255, 255, .9);
  static const muted = Color.fromRGBO(255, 255, 255, .45);

  static const background = black;
  static const surface = Color(0xFF202020);
  static const surfaceHigh = Color(0xFF2A2A2A);
  static const outline = Color(0xFF3A3A3A);

  /// Text and icons drawn on top of [highlight]; [white] fails AA there.
  static const onHighlight = Color(0xFF08140C);

  static const gradientStart = black;
  static const gradientEnd = Color(0xFF0B3A21);
  static const overlay = Color(0xB314251B);
  static const scrim = Color(0xEB08140C);

  static const staticScreenHeaderBackground = Colors.transparent;
  static const flexibleScreenHeaderBackground = Color.fromRGBO(
    20,
    168,
    79,
    .25,
  );
}
