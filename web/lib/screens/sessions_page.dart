import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// TEMPORARY (step 6.4b): the menu already opens this page.
/// Coming in step 6.4c: the table of all sessions, with search and filters.
class SessionsPage extends StatelessWidget {
  const SessionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        Semantics(
          header: true,
          child: Text('Sessions', style: AppText.wPageTitle.copyWith(color: AppColors.navy)),
        ),
        const SizedBox(height: 8),
        Text('Coming in step 6.4c: the table of all sessions, with search and filters.', style: AppText.wBody.copyWith(color: AppColors.muted)),
      ],
    );
  }
}
