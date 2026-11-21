import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../settings_labels.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';

/// "To ask a question": three long choices, one per line (design screens 3 and 8).
class AskModeChoice extends StatelessWidget {
  const AskModeChoice({super.key, required this.selected, required this.onChanged});

  final AskMode selected;
  final ValueChanged<AskMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, AppSpace.s4, 18, AppSpace.s4),
      decoration: BoxDecoration(color: AppColors.gray100, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('To ask a question', style: AppText.mRow.copyWith(color: AppColors.navy)),
          ),
          const SizedBox(height: AppSpace.s3),
          for (final mode in AskMode.values) ...[
            _button(mode),
            if (mode != AskMode.values.last) const SizedBox(height: AppSpace.s2),
          ],
        ],
      ),
    );
  }

  Widget _button(AskMode mode) {
    final isSelected = selected == mode;
    final label = SettingsLabels.askMode[mode]!;
    return Semantics(
      selected: isSelected,
      button: true,
      label: 'To ask a question, $label',
      excludeSemantics: true,
      onTap: () => onChanged(mode), // TalkBack double-tap (the label hides the button's own tap)
      child: SizedBox(
        height: 56,
        child: TextButton(
          onPressed: () => onChanged(mode),
          style: TextButton.styleFrom(
            backgroundColor: isSelected ? AppColors.sun : AppColors.white,
            foregroundColor: AppColors.navy,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: isSelected ? AppColors.sun : AppColors.border),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppText.mBody.copyWith(fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400),
                ),
              ),
              if (isSelected) const Icon(AppIcons.check, color: AppColors.navy),
            ],
          ),
        ),
      ),
    );
  }
}
