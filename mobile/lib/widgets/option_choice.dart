import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';

/// A setting where the user picks one option (Language, Speaking speed...).
/// The selected option is warm yellow (sun) with bold navy text,
/// and the screen reader says "selected".
class OptionChoice<T> extends StatelessWidget {
  const OptionChoice({
    super.key,
    required this.title,
    required this.options,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
  });

  final String title;
  final List<T> options;
  final String Function(T option) labelOf;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, AppSpace.s4, 18, AppSpace.s4),
      decoration: BoxDecoration(
        color: AppColors.gray100,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppText.mRow.copyWith(color: AppColors.navy)),
          ),
          const SizedBox(height: AppSpace.s3),
          Row(
            children: [
              for (var i = 0; i < options.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(child: _optionButton(options[i])),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _optionButton(T option) {
    final isSelected = option == selected;
    final label = labelOf(option);
    return Semantics(
      selected: isSelected,
      button: true,
      label: '$title, $label',
      excludeSemantics: true,
      onTap: () => onChanged(option), // TalkBack double-tap (the label hides the button's own tap)
      child: SizedBox(
        height: 52,
        child: TextButton(
          onPressed: () => onChanged(option),
          style: TextButton.styleFrom(
            backgroundColor: isSelected ? AppColors.sun : AppColors.white,
            foregroundColor: AppColors.navy,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s1),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: isSelected ? AppColors.sun : AppColors.border),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppText.mBody.copyWith(
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
