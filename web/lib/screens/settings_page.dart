import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// TEMPORARY (step 6.4b): the menu already opens this page.
/// Coming in step 6.4d: change the phone app's settings from here.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        Semantics(
          header: true,
          child: Text(
            'Settings',
            style: AppText.wPageTitle.copyWith(color: AppColors.navy),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          "Coming in step 6.4d: change the phone app's settings from here.",
          style: AppText.wBody.copyWith(color: AppColors.muted),
        ),
      ],
    );
  }
}
