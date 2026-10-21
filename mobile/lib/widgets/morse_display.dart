import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/morse.dart';

/// Shows the word being vibrated in vibration mode:
/// letters already done are gray, the current letter is yellow,
/// the next ones are dashed. Under it, the dots and dashes of the current letter.
/// Useful for low-vision users and for a helper who follows along.
class MorseDisplay extends StatelessWidget {
  const MorseDisplay({
    super.key,
    required this.text,
    required this.currentIndex,
    this.meaning,
  });

  /// The short message, e.g. "DOOR R 3".
  final String text;

  /// Index in [text] of the letter vibrating now, or -1 when nothing plays.
  final int currentIndex;

  /// Plain meaning for helpers, e.g. "A door on your right, about 3 meters away."
  final String? meaning;

  @override
  Widget build(BuildContext context) {
    final upper = text.toUpperCase();
    final hasCurrent = currentIndex >= 0 && currentIndex < upper.length && upper[currentIndex] != ' ';
    final currentCode = hasCurrent ? Morse.codeOf(upper[currentIndex]) : null;

    return Semantics(
      label: hasCurrent ? 'Spelling $upper, now the letter ${upper[currentIndex]}' : 'Message $upper',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < upper.length; i++)
                upper[i] == ' ' ? const SizedBox(width: 10, height: 60) : _letterBox(upper[i], i),
            ],
          ),
          const SizedBox(height: AppSpace.s3),
          if (currentCode != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.sunTint,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: [
                  Text('${upper[currentIndex]} =', style: AppText.mRow.copyWith(color: AppColors.navy)),
                  const SizedBox(width: AppSpace.s3),
                  for (final symbol in currentCode.split('')) ...[
                    Container(
                      width: symbol == '.' ? 14 : 44,
                      height: 14,
                      decoration: BoxDecoration(
                        color: AppColors.navy,
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                    const SizedBox(width: AppSpace.s2),
                  ],
                  const Spacer(),
                  Flexible(
                    child: Text(
                      Morse.describe(currentCode),
                      textAlign: TextAlign.end,
                      style: AppText.mCaption.copyWith(color: AppColors.muted, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          if (meaning != null) ...[
            const SizedBox(height: AppSpace.s3),
            Text(meaning!, style: AppText.mCaption.copyWith(color: AppColors.muted)),
          ],
        ],
      ),
    );
  }

  Widget _letterBox(String char, int index) {
    final isCurrent = index == currentIndex;
    final isDone = currentIndex >= 0 && index < currentIndex;

    final Color background;
    final Color textColor;
    Border? border;
    if (isCurrent) {
      background = AppColors.sun;
      textColor = AppColors.navy;
      border = Border.all(color: AppColors.navy, width: 3);
    } else if (isDone) {
      background = AppColors.gray100;
      textColor = AppColors.muted;
    } else {
      background = AppColors.white;
      textColor = AppColors.muted;
      border = Border.all(color: AppColors.border, width: 2);
    }

    return Container(
      width: 44,
      height: 60,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: border,
      ),
      child: Text(
        char,
        style: AppText.mTitle.copyWith(color: textColor, fontSize: 30, height: 1),
      ),
    );
  }
}
