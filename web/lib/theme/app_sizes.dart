/// Spacing, corner radius and tap-target sizes from the design system.
class AppSpace {
  AppSpace._();
  static const double s1 = 4; // label to value
  static const double s2 = 8; // between option buttons
  static const double s3 = 12; // between list rows
  static const double s4 = 16; // mobile side gutter
  static const double s5 = 20; // bottom sheet padding
  static const double s6 = 24; // large web cards
  static const double s8 = 32; // web page padding
}

class AppRadius {
  AppRadius._();
  static const double sm = 10; // chips, badges
  static const double md = 16; // inputs, option buttons, rows
  static const double lg = 22; // primary buttons, settings groups
  static const double xl = 32; // top corners of the bottom sheet
  static const double pill = 999; // status pills, switches
}

/// Minimum tap sizes. Never go below [min] for anything a blind user taps.
class AppTouch {
  AppTouch._();
  static const double min = 48; // back button, switches
  static const double row = 56; // option buttons, settings rows
  static const double primary = 76; // Start, Next, Sign in
  static const double hero = 88; // "Ask a question" on the live screen
}
