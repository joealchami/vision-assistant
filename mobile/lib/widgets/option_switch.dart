import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';

/// An on/off setting (Obstacle alerts, Vibration...).
/// Shows the word "On" or "Off" next to the switch, so color is never the only signal.
class OptionSwitch extends StatelessWidget {
  const OptionSwitch({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.hint,
  });

  final String title;
  final String? hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    // MergeSemantics: the screen reader reads "Obstacle alerts, switch, on" as one item.
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.gray100,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.mRow.copyWith(color: AppColors.navy)),
                    if (hint != null) ...[
                      const SizedBox(height: 2),
                      Text(hint!, style: AppText.mCaption.copyWith(color: AppColors.muted)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s2),
              ExcludeSemantics(
                child: Text(
                  value ? 'On' : 'Off',
                  style: AppText.mCaption.copyWith(
                    fontWeight: FontWeight.w700,
                    color: value ? AppColors.tealDark : AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.s2),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}
