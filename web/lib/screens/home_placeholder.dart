import 'package:flutter/material.dart';

import '../services/web_auth.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// TEMPORARY (step 6.4a): shows who is signed in, with Sign out.
/// Step 6.4b replaces it with the real dashboard (side menu + Overview).
class HomePlaceholder extends StatelessWidget {
  const HomePlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final user = WebAuth.currentUser;
    return Scaffold(
      backgroundColor: AppColors.gray100,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Signed in', style: AppText.wPageTitle.copyWith(color: AppColors.navy)),
            const SizedBox(height: 8),
            Text(user?.displayName ?? user?.email ?? '', style: AppText.wBody.copyWith(color: AppColors.charcoal)),
            const SizedBox(height: 4),
            SelectableText('uid: ${user?.uid ?? ''}', style: AppText.wSmall.copyWith(color: AppColors.muted)),
            const SizedBox(height: 24),
            TextButton(
              onPressed: WebAuth.signOut,
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              child: const Text('Sign out'),
            ),
          ],
        ),
      ),
    );
  }
}
