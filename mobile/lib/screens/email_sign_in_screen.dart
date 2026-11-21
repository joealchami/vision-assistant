import 'dart:async';

import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/haptics.dart';
import '../voice/speaker.dart';
import '../voice/voice_prompts.dart';
import '../widgets/big_button.dart';

/// Email + password: sign in, or create a new account.
/// Every message is shown AND spoken, so it works without looking at the screen.
class EmailSignInScreen extends StatefulWidget {
  const EmailSignInScreen({super.key});

  @override
  State<EmailSignInScreen> createState() => _EmailSignInScreenState();
}

class _EmailSignInScreenState extends State<EmailSignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false;
  bool _busy = false;
  String? _problem; // the last error, shown in the red box

  String _t(String id) => VoicePrompts.get(id, AppSettings.language);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Speaker.instance.say(_t(PromptId.emailSigninOpen), priority: SpeechPriority.answer);
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool create}) async {
    if (_busy) return;
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      _showProblem(PromptId.authMissingFields);
      return;
    }

    FocusScope.of(context).unfocus(); // hide the keyboard
    setState(() {
      _busy = true;
      _problem = null;
    });

    final problem = create
        ? await AuthService.createAccount(email, password)
        : await AuthService.signIn(email, password);
    if (!mounted) return;

    if (problem != null) {
      setState(() => _busy = false);
      _showProblem(problem);
      return;
    }

    unawaited(Speaker.instance.say(
      _t(create ? PromptId.accountCreated : PromptId.signinOk),
      priority: SpeechPriority.answer,
    ));
    // The start router has already switched to the camera door underneath:
    // close this screen to reveal it.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _showProblem(String promptId) {
    final text = _t(promptId);
    setState(() => _problem = text);
    Haptics.error();
    Speaker.instance.say(text, priority: SpeechPriority.answer);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.navy,
        elevation: 0,
        title: Text('Sign in with email', style: AppText.mRow.copyWith(color: AppColors.navy)),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.s5, AppSpace.s2, AppSpace.s5, AppSpace.s6),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    children: [
                      _label('Email'),
                      Semantics(
                        label: 'Email', // TalkBack: "Email, edit box" (step 6.12)
                        child: TextField(
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        style: AppText.mBody.copyWith(fontSize: 19),
                        decoration: const InputDecoration(hintText: 'name@example.com'),
                        ),
                      ),
                      const SizedBox(height: AppSpace.s5),
                      _label('Password'),
                      Semantics(
                        label: 'Password', // TalkBack: "Password, edit box"
                        child: TextField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: !_showPassword,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(create: false),
                        style: AppText.mBody.copyWith(fontSize: 19),
                        decoration: InputDecoration(
                          suffixIcon: IconButton(
                            tooltip: _showPassword ? 'Hide password' : 'Show password',
                            icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                            onPressed: () => setState(() => _showPassword = !_showPassword),
                          ),
                        ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.s2),
                      Text(
                        'At least 6 characters',
                        style: AppText.mCaption.copyWith(color: AppColors.muted),
                      ),
                      if (_problem != null) ...[
                        const SizedBox(height: AppSpace.s5),
                        _problemBox(_problem!),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.s4),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(bottom: AppSpace.s3),
                    child: Center(child: CircularProgressIndicator(color: AppColors.teal)),
                  ),
                BigButton(
                  label: 'Sign in',
                  onPressed: _busy ? null : () => _submit(create: false),
                ),
                const SizedBox(height: AppSpace.s3),
                BigButton(
                  label: 'Create a new account',
                  variant: BigButtonVariant.secondary,
                  onPressed: _busy ? null : () => _submit(create: true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.s2),
        child: Text(text, style: AppText.mRow.copyWith(color: AppColors.navy)),
      );

  Widget _problemBox(String text) => Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(AppSpace.s4),
          decoration: BoxDecoration(
            color: AppColors.redTint,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(AppIcons.alert, color: AppColors.red),
              const SizedBox(width: AppSpace.s3),
              Expanded(child: Text(text, style: AppText.mBody.copyWith(color: AppColors.red))),
            ],
          ),
        ),
      );
}
