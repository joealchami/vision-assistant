import 'package:flutter/material.dart';

import '../services/web_auth.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';

/// Web design "Login": a navy panel that explains the dashboard,
/// and a sign-in card (Google or email). Same accounts as the phone app.
/// Wide screen: side by side. Narrow screen: one above the other.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _message;
  bool _messageIsError = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _do(Future<String?> Function() action, {bool isReset = false}) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final message = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
      // "Email sent..." after a reset is good news, not an error.
      _messageIsError = !(isReset && message != null && message.startsWith('Email sent'));
    });
    // Success: nothing to do here, the page switches by itself (auth stream).
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 900;
          final panels = [
            _introPanel(wide),
            _signInPanel(wide),
          ];
          return wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final p in panels) Expanded(child: p),
                ])
              : ListView(children: panels);
        },
      ),
    );
  }

  Widget _introPanel(bool wide) {
    return Container(
      color: AppColors.navy,
      padding: EdgeInsets.all(wide ? 56 : AppSpace.s6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(color: AppColors.teal, borderRadius: BorderRadius.circular(20)),
                child: const Icon(AppIcons.appMark, color: AppColors.white, size: 34),
              ),
              const SizedBox(width: 14),
              Text('Vision Assistant', style: AppText.wSection.copyWith(color: AppColors.white, fontSize: 24)),
            ],
          ),
          const SizedBox(height: 28),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Text(
              'Everything the phone saw, in one place.',
              style: AppText.wPageTitle.copyWith(color: AppColors.white, fontSize: wide ? 46 : 34, height: 1.1),
            ),
          ),
          const SizedBox(height: 28),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Text(
              'Each time the app is opened, a new session is saved: descriptions, questions and alerts. '
              'Review them here as the user, or as family.',
              style: AppText.wBody.copyWith(color: AppColors.hairline, fontSize: 19, height: 1.5),
            ),
          ),
          const SizedBox(height: 28),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final chip in ['Sessions by date', 'Search and filters', 'Statistics', 'Family access'])
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: AppColors.navy700, borderRadius: BorderRadius.circular(10)),
                  child: Text(chip, style: AppText.wSmall.copyWith(color: AppColors.white, fontSize: 15)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _signInPanel(bool wide) {
    return Container(
      color: AppColors.gray100,
      padding: EdgeInsets.symmetric(horizontal: AppSpace.s8, vertical: wide ? 56 : AppSpace.s6),
      alignment: Alignment.center,
      child: _scrollIfWide(
        wide,
        Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(36),
          decoration: BoxDecoration(
            color: AppColors.white,
            border: Border.all(color: AppColors.hairline),
            borderRadius: BorderRadius.circular(24),
          ),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text('Sign in', style: AppText.wPageTitle.copyWith(color: AppColors.navy, fontSize: 28)),
                ),
                const SizedBox(height: 6),
                Text('Use the same account as the mobile app.',
                    style: AppText.wBody.copyWith(color: AppColors.muted)),
                const SizedBox(height: 18),
                _button(
                  label: 'Continue with Google',
                  color: AppColors.teal,
                  onPressed: () => _do(WebAuth.signInWithGoogle),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(child: Divider(color: AppColors.hairline)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text('or with email', style: AppText.wSmall.copyWith(color: AppColors.muted)),
                    ),
                    const Expanded(child: Divider(color: AppColors.hairline)),
                  ],
                ),
                const SizedBox(height: 18),
                _label('Email'),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(hintText: 'name@example.com'),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: _label('Password')),
                    TextButton(
                      onPressed: _busy ? null : () => _do(() => WebAuth.sendPasswordReset(_email.text), isReset: true),
                      child: const Text('Forgot password?'),
                    ),
                  ],
                ),
                TextField(
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _do(() => WebAuth.signIn(_email.text, _password.text)),
                ),
                const SizedBox(height: 18),
                _button(
                  label: 'Sign in',
                  color: AppColors.navy,
                  onPressed: () => _do(() => WebAuth.signIn(_email.text, _password.text)),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 14),
                  Semantics(
                    liveRegion: true, // screen readers read it at once
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _messageIsError ? AppColors.redTint : AppColors.tealTint,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        _message!,
                        style: AppText.wBody.copyWith(color: _messageIsError ? AppColors.red : AppColors.tealDark),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Text(
                  'Family member? Sign in with the email you were invited with. Your invite appears right after.',
                  style: AppText.wSmall.copyWith(color: AppColors.muted, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Wide screen: the card scrolls by itself if the window is short.
  /// Narrow screen: the whole page already scrolls (ListView).
  Widget _scrollIfWide(bool wide, Widget child) => wide ? SingleChildScrollView(child: child) : child;

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: AppText.wBody.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700, fontSize: 15)),
      );

  Widget _button({required String label, required Color color, required VoidCallback onPressed}) {
    return SizedBox(
      height: 54,
      child: TextButton(
        onPressed: _busy ? null : onPressed,
        style: TextButton.styleFrom(
          backgroundColor: color,
          foregroundColor: AppColors.white,
          disabledBackgroundColor: AppColors.border,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: _busy
            ? const SizedBox(
                width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.white))
            : Text(label, style: AppText.wBody.copyWith(fontWeight: FontWeight.w700, fontSize: 17)),
      ),
    );
  }
}
