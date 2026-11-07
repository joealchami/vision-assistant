import 'package:flutter/material.dart';

/// Colors from the Vision Assistant design system.
///
/// One meaning per color:
/// - teal  = "you can do this" (primary action, active, switch On)
/// - sun   = "this is selected" (chosen option, active filter) - always navy text on it
/// - red   = "danger" (alerts, delete) - always with a word and an icon
class AppColors {
  AppColors._();

  static const navy = Color(0xFF142B4A); // brand, headings, text on sun
  static const navy700 = Color(0xFF1D3A60); // raised areas on navy
  static const teal = Color(0xFF087F8C); // primary action
  static const tealDark = Color(0xFF06666F); // teal used as text
  static const tealTint = Color(0xFFE6F4F5); // answer cards, icon tiles
  static const sun = Color(0xFFF6C945); // selected / in focus
  static const sunTint = Color(0xFFFEF6DC); // soft highlight behind a selected card
  static const white = Color(0xFFFFFFFF); // main background
  static const gray100 = Color(0xFFF1F5F9); // secondary background
  static const hairline = Color(0xFFE2E8F0); // dividers
  static const border = Color(0xFFCBD5E1); // input and option borders
  static const charcoal = Color(0xFF1F2937); // body text
  static const muted = Color(0xFF475569); // captions (lightest text allowed)
  static const red = Color(0xFFB42318); // alerts and destructive actions only
  static const redTint = Color(0xFFFEF3F2);
  static const redBorder = Color(0xFFFDA29B);
  static const camera = Color(0xFF1E2A3A); // behind the live camera image
}
