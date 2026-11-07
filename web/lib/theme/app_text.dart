import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Text styles from the design system. One family everywhere:
/// Atkinson Hyperlegible (made by the Braille Institute for low-vision readers).
///
/// Styles have no color on purpose: the widget or theme decides the color.
class AppText {
  AppText._();

  static const fontFamily = 'Atkinson Hyperlegible';

  static TextStyle _style(double size, double lineHeight, FontWeight weight) {
    return GoogleFonts.getFont(
      fontFamily,
      textStyle: TextStyle(
        fontSize: size,
        height: lineHeight / size,
        fontWeight: weight,
      ),
    );
  }

  // Mobile
  static TextStyle get mTitle => _style(30, 36, FontWeight.w700); // screen titles
  static TextStyle get mAnswer => _style(24, 31, FontWeight.w700); // spoken text, word for word
  static TextStyle get mButton => _style(22, 28, FontWeight.w700); // big button label
  static TextStyle get mRow => _style(19, 26, FontWeight.w700); // settings rows, options
  static TextStyle get mBody => _style(17, 25, FontWeight.w400); // explanations
  static TextStyle get mCaption => _style(15, 21, FontWeight.w400); // hints (smallest on phone)

  // Web dashboard
  static TextStyle get wPageTitle => _style(32, 40, FontWeight.w700);
  static TextStyle get wStat => _style(36, 40, FontWeight.w700);
  static TextStyle get wSection => _style(20, 28, FontWeight.w700);
  static TextStyle get wBody => _style(16, 24, FontWeight.w400);
  static TextStyle get wSmall => _style(14, 20, FontWeight.w400);
}
