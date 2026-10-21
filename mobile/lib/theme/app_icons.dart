import 'package:flutter/material.dart';

/// Every icon the app uses, in one place.
///
/// The design system uses the Lucide icon style (outline, rounded ends).
/// These Material icons are close matches that need no extra package.
/// To switch to Lucide later, change only this file.
///
/// Rule: an icon never stands alone. It has a visible label, or a
/// semantic label when the button is icon-only (Settings, Back).
class AppIcons {
  AppIcons._();

  static const appMark = Icons.visibility_outlined; // eye
  static const camera = Icons.photo_camera_outlined;
  static const mic = Icons.mic_none_rounded; // ask, listening
  static const spoken = Icons.volume_up_outlined; // spoken aloud
  static const settings = Icons.tune_rounded; // sliders
  static const alert = Icons.warning_amber_rounded;
  static const sessions = Icons.schedule_rounded; // clock
  static const stats = Icons.bar_chart_rounded;
  static const back = Icons.chevron_left_rounded;
  static const check = Icons.check_rounded;
  static const vibration = Icons.vibration_rounded; // vibration mode
  static const live = Icons.fiber_manual_record_rounded; // live dot
}
