import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';

enum BigButtonVariant { hero, primary, secondary, danger }

/// The main way to act on a mobile screen.
/// Use one hero or primary button per screen, at the bottom.
///
/// - hero: 88 px teal, only "Ask a question" on the live screen
/// - primary: 76 px teal (Start, Next, Done, Sign in)
/// - secondary: 68 px white with a navy border
/// - danger: red text on red tint (Delete, Sign out)
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = BigButtonVariant.primary,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final BigButtonVariant variant;

  @override
  Widget build(BuildContext context) {
    final double height;
    final Color background;
    final Color foreground;
    final BorderSide side;
    final TextStyle textStyle;

    switch (variant) {
      case BigButtonVariant.hero:
        height = AppTouch.hero;
        background = AppColors.teal;
        foreground = AppColors.white;
        side = BorderSide.none;
        textStyle = AppText.mButton;
      case BigButtonVariant.primary:
        height = AppTouch.primary;
        background = AppColors.teal;
        foreground = AppColors.white;
        side = BorderSide.none;
        textStyle = AppText.mButton.copyWith(fontSize: 21);
      case BigButtonVariant.secondary:
        height = 68;
        background = AppColors.white;
        foreground = AppColors.navy;
        side = const BorderSide(color: AppColors.navy, width: 2);
        textStyle = AppText.mRow;
      case BigButtonVariant.danger:
        height = AppTouch.row;
        background = AppColors.redTint;
        foreground = AppColors.red;
        side = const BorderSide(color: AppColors.redBorder);
        textStyle = AppText.mRow.copyWith(fontSize: 17);
    }

    return SizedBox(
      width: double.infinity,
      height: height,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: AppColors.gray100,
          disabledForegroundColor: AppColors.muted,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: side,
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: variant == BigButtonVariant.hero ? 32 : 26),
              const SizedBox(width: AppSpace.s3),
            ],
            Flexible(
              child: Text(label, style: textStyle, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}
