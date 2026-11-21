import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';

enum AlertLevel { stop, careful }

/// Red banner at the top of the live screen for danger.
/// Always shown together with speech (ALERT_STOP / ALERT_CAREFUL)
/// and vibration (Haptics.stop / Haptics.careful). Never color alone.
class AlertBanner extends StatelessWidget {
  const AlertBanner({
    super.key,
    required this.level,
    required this.message,
    this.title,
    this.showMeta = true,
  });

  final AlertLevel level;

  /// For example: "Stairs going down, about 1 meter ahead."
  final String message;

  /// Defaults to "Stop" or "Careful".
  final String? title;
  final bool showMeta;

  @override
  Widget build(BuildContext context) {
    final isStop = level == AlertLevel.stop;
    final heading = title ?? (isStop ? 'Stop' : 'Careful');

    // Not a liveRegion: the app already speaks every alert itself, and TalkBack
    // reading it too would talk over it (step 6.12). It is still read when touched.
    return Semantics(
      container: true,
      label: '$heading. $message',
      child: ExcludeSemantics(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, AppSpace.s4),
          decoration: BoxDecoration(
            color: AppColors.red,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(AppIcons.alert, color: AppColors.white, size: isStop ? 36 : 30),
                  const SizedBox(width: AppSpace.s3),
                  Text(
                    heading,
                    style: AppText.mTitle.copyWith(
                      color: AppColors.white,
                      fontSize: isStop ? 32 : 26,
                      height: 1,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s2),
              Text(
                message,
                style: AppText.mAnswer.copyWith(color: AppColors.white, fontSize: 21),
              ),
              if (showMeta) ...[
                const SizedBox(height: AppSpace.s2),
                Text(
                  'Vibrating · spoken aloud',
                  style: AppText.mCaption.copyWith(color: AppColors.white),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The red frame drawn around the whole live screen during a Stop alert.
/// Put it on top of the screen in a Stack.
class StopFrame extends StatelessWidget {
  const StopFrame({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.red, width: 8),
        ),
      ),
    );
  }
}
