import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/i18n/lang.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../utils/validators.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/confirm_dialog.dart';
import 'auth_header.dart';
import '../../widgets/motion.dart';

/// Forgot password: 1) email -> a 6-digit code is emailed, 2) code + new password.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late final ApiClient _api = context.read<AuthProvider>().repository.api;
  bool _codeSent = false;
  bool _busy = false;
  bool _emailReady = true;
  String? _error;

  @override
  void dispose() {
    for (final c in [_email, _code, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await _api.post('/auth/forgot-password', auth: false, body: {'email': _email.text.trim()})
          as Map<String, dynamic>;
      setState(() {
        _codeSent = true;
        _emailReady = r['email_configured'] as bool? ?? true;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.post('/auth/reset-password', auth: false, body: {
        'email': _email.text.trim(),
        'code': _code.text.trim(),
        'new_password': _password.text,
      });
      if (!mounted) return;
      showMessage(context, 'Password changed. Please log in with your new password.');
      context.go('/login');
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: staggered([
                AuthHeader(
                  title: tr('Reset your password'),
                  subtitle: _codeSent
                      ? 'Enter the 6-digit code sent to ${_email.text.trim()} and choose a new password.'
                      : 'Enter your account email. We will send you a 6-digit code.',
                ),
                AppTextField(
                  label: tr('Email'),
                  controller: _email,
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: Validators.email,
                  textInputAction: _codeSent ? TextInputAction.next : TextInputAction.done,
                  onSubmitted: (_) => _codeSent ? null : _sendCode(),
                ),
                if (_codeSent) ...[
                  if (!_emailReady)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(color: AppColors.warningTint, borderRadius: BorderRadius.circular(12)),
                      child: const Text(
                          'Email sending is not set up on the server yet. For testing, the code is shown in the '
                          'START_BACKEND window on the laptop.'),
                    ),
                  AppTextField(
                    label: '6-digit code',
                    controller: _code,
                    icon: Icons.pin_outlined,
                    keyboardType: TextInputType.number,
                    validator: (v) => RegExp(r'^\d{6}$').hasMatch((v ?? '').trim()) ? null : 'Enter the 6 digits',
                  ),
                  AppTextField(
                    label: tr('New password'),
                    controller: _password,
                    icon: Icons.lock_outline,
                    isPassword: true,
                    validator: Validators.password,
                  ),
                PasswordStrength(controller: _password),
                  AppTextField(
                    label: tr('Confirm password'),
                    controller: _confirm,
                    icon: Icons.lock_outline,
                    isPassword: true,
                    validator: Validators.confirmPassword(() => _password.text),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _reset(),
                  ),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_error!, style: TextStyle(color: AppColors.critical)),
                  ),
                AppButton(
                  label: _codeSent ? 'Change password' : 'Send code',
                  loading: _busy,
                  onPressed: _codeSent ? _reset : _sendCode,
                ),
                if (_codeSent)
                  TextButton(onPressed: _busy ? null : _sendCode, child: const Text('Send a new code')),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
