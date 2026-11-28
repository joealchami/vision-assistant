import 'package:flutter/material.dart';

import '../services/my_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import 'download.dart';

/// Settings -> "Your data" (step 6.11): download everything, delete the
/// history, or delete the account. Each delete asks first.
class MyDataSection extends StatelessWidget {
  const MyDataSection({super.key, required this.uid, required this.toast});

  final String uid;
  final void Function(String text, {bool error}) toast;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.tealTint, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              const Icon(Icons.lock_outline, color: AppColors.tealDark),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'No voice recording is ever stored. Pictures are kept only if you turn on '
                  '"Keep pictures for replay" or "Record session video", for 7 days, and every face '
                  'in them is blurred on the phone before it is saved.',
                  style: AppText.wSmall.copyWith(color: AppColors.tealDark, height: 1.5),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _button(context, 'Download my data', Icons.download, AppColors.navy, () => _download(context)),
            _button(context, 'Delete pictures and videos', Icons.hide_image_outlined, AppColors.red,
                () => _deletePictures(context)),
            _button(context, 'Delete my history', Icons.delete_sweep_outlined, AppColors.red, () => _deleteHistory(context)),
            _button(context, 'Delete my account', Icons.person_off_outlined, AppColors.red, () => _deleteAccount(context),
                filled: true),
          ],
        ),
      ],
    );
  }

  Widget _button(BuildContext context, String label, IconData icon, Color color, VoidCallback onTap,
      {bool filled = false}) {
    return SizedBox(
      height: 48,
      child: TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 20),
        label: Text(label),
        style: TextButton.styleFrom(
          backgroundColor: filled ? color : AppColors.white,
          foregroundColor: filled ? AppColors.white : color,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: color),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ actions

  Future<void> _download(BuildContext context) async {
    toast('Preparing your file…');
    try {
      final json = await MyData.exportJson(uid);
      final today = DateTime.now().toIso8601String().substring(0, 10);
      downloadTextFile('vision-assistant-data-$today.json', json);
      toast('Downloaded: vision-assistant-data-$today.json');
    } catch (e) {
      toast('Not downloaded: $e', error: true);
    }
  }

  Future<void> _deletePictures(BuildContext context) async {
    final ok = await _ask(
      context,
      title: 'Delete all pictures and videos?',
      text: 'Every replay picture and session video will be deleted. The history (what was said, '
          'the objects and the times) stays. This cannot be undone.',
      action: 'Delete pictures',
    );
    if (!ok) return;
    toast('Deleting pictures…');
    try {
      final n = await MyData.deletePictures(uid);
      toast('Deleted $n pictures.');
    } catch (e) {
      toast('Not finished: $e', error: true);
    }
  }

  Future<void> _deleteHistory(BuildContext context) async {
    final ok = await _ask(
      context,
      title: 'Delete all your history?',
      text: 'Every session and everything that was said will be deleted, for you and for your family. '
          'Your account, settings and family access stay. This cannot be undone.',
      action: 'Delete history',
    );
    if (!ok) return;
    toast('Deleting…');
    try {
      final n = await MyData.deleteHistory(uid);
      toast('Deleted $n sessions.');
    } catch (e) {
      toast('Not finished: $e', error: true);
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    if (!MyData.signedInRecently) {
      toast('For your safety, sign out and sign in again, then delete the account within 4 minutes.', error: true);
      return;
    }
    final ok = await _ask(
      context,
      title: 'Delete your account?',
      text: 'Everything will be deleted: your history, settings, family access and the account itself. '
          'The phone app will be signed out. This cannot be undone.\n\nType DELETE to confirm.',
      action: 'Delete my account',
      typeToConfirm: 'DELETE',
    );
    if (!ok) return;
    final problem = await MyData.deleteAccount(progress: (step) => toast(step));
    if (problem != null) toast(problem, error: true);
    // When it worked, Firebase signs out and the page goes back to Sign in by itself.
  }

  /// "Are you sure?" with a red button. With [typeToConfirm], the button only
  /// works after that word is typed.
  Future<bool> _ask(BuildContext context,
      {required String title, required String text, required String action, String? typeToConfirm}) async {
    final typed = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialog) {
          final ready = typeToConfirm == null || typed.text.trim() == typeToConfirm;
          return AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text),
                  if (typeToConfirm != null) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: typed,
                      autofocus: true,
                      onChanged: (_) => setDialog(() {}),
                      decoration: InputDecoration(hintText: typeToConfirm),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
              TextButton(
                onPressed: ready ? () => Navigator.of(dialogContext).pop(true) : null,
                style: TextButton.styleFrom(foregroundColor: AppColors.red),
                child: Text(action),
              ),
            ],
          );
        },
      ),
    );
    return result ?? false;
  }
}
