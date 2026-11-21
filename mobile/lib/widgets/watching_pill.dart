import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';

/// Yellow pill on the live screen while a family member watches from the web.
/// Privacy: the user always knows who is watching, and one tap stops sharing.
/// When it appears, also speak PromptId.watchingStarted.
class WatchingPill extends StatelessWidget {
  const WatchingPill({super.key, required this.viewerName, required this.onStop});

  final String viewerName;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final initial = viewerName.isEmpty ? '?' : viewerName[0].toUpperCase();

    return Semantics(
      button: true,
      label: '$viewerName is watching live',
      onTapHint: 'stop sharing',
      excludeSemantics: true,
      onTap: onStop, // TalkBack double-tap
      child: Material(
        color: AppColors.sun,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          onTap: onStop,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: AppColors.navy,
                    child: Text(
                      initial,
                      style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$viewerName is watching',
                        style: AppText.mRow.copyWith(color: AppColors.navy, fontSize: 16, height: 1.2),
                      ),
                      Text(
                        'Tap to stop sharing',
                        style: AppText.mCaption.copyWith(color: AppColors.navy, fontSize: 13, height: 1.2),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
