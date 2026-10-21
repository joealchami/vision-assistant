import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import 'big_button.dart';

/// The white bottom sheet on the live screen.
/// Shows exactly the words being spoken, plus the "Ask a question" button.
class AnswerSheet extends StatelessWidget {
  const AnswerSheet({
    super.key,
    required this.text,
    required this.onAsk,
    this.status = 'Just now · spoken aloud',
    this.question,
    this.askLabel = 'Ask a question',
    this.hint = 'Tap: describe · Double-tap: ask · Shake: repeat',
  });

  /// The spoken description or answer, word for word.
  final String text;

  /// The user's question, shown in a "You asked" box when set.
  final String? question;

  final String status;
  final String askLabel;
  final String hint;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(AppSpace.s5, 22, AppSpace.s5, AppSpace.s8),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (question != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: AppSpace.s3),
              decoration: BoxDecoration(
                color: AppColors.gray100,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('You asked', style: AppText.mCaption.copyWith(color: AppColors.muted)),
                  const SizedBox(height: AppSpace.s1),
                  Text(question!, style: AppText.mRow.copyWith(color: AppColors.navy)),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          ExcludeSemantics(
            child: Row(
              children: [
                const Icon(AppIcons.spoken, size: 18, color: AppColors.muted),
                const SizedBox(width: AppSpace.s2),
                Text(status, style: AppText.mCaption.copyWith(color: AppColors.muted)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // liveRegion: screen readers announce new text automatically.
          Semantics(
            liveRegion: true,
            child: Text(text, style: AppText.mAnswer.copyWith(color: AppColors.navy)),
          ),
          const SizedBox(height: AppSpace.s4),
          BigButton(
            label: askLabel,
            icon: AppIcons.mic,
            variant: BigButtonVariant.hero,
            onPressed: onAsk,
          ),
          const SizedBox(height: AppSpace.s4),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: AppText.mCaption.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
