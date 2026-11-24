import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/data/repositories/user_repo.dart';
import 'package:randomchat/core/theme.dart';
import 'package:randomchat/core/services/request_error_service.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen>
    with SingleTickerProviderStateMixin {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final TextEditingController _username = TextEditingController();

  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _confirmFocus = FocusNode();
  final FocusNode _usernameFocus = FocusNode();

  bool _loading = false;
  bool _obscure = true;
  bool _hasSubmittedOnce = false;

  late final AnimationController _fadeCtrl;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();

    // Validation lifecycle: Check on blur
    _usernameFocus.addListener(() {
      if (!_usernameFocus.hasFocus && _hasSubmittedOnce) {
        _formKey.currentState?.validate();
      }
    });
    _emailFocus.addListener(() {
      if (!_emailFocus.hasFocus && _hasSubmittedOnce) {
        _formKey.currentState?.validate();
      }
    });
    _passwordFocus.addListener(() {
      if (!_passwordFocus.hasFocus && _hasSubmittedOnce) {
        _formKey.currentState?.validate();
      }
    });
    _confirmFocus.addListener(() {
      if (!_confirmFocus.hasFocus && _hasSubmittedOnce) {
        _formKey.currentState?.validate();
      }
    });
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _username.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    _usernameFocus.dispose();
    super.dispose();
  }

  double _calculatePasswordStrength(String password) {
    if (password.isEmpty) return 0.0;
    double score = 0.0;
    if (password.length >= 6) score += 0.25;
    if (password.length >= 10) score += 0.25;
    if (RegExp(r'[A-Z]').hasMatch(password) && RegExp(r'[a-z]').hasMatch(password)) {
      score += 0.25;
    }
    if (RegExp(r'[0-9]').hasMatch(password) || RegExp(r'[^A-Za-z0-9]').hasMatch(password)) {
      score += 0.25;
    }
    return score.clamp(0.0, 1.0);
  }

  Color _getStrengthColor(BuildContext context, double strength) {
    if (strength <= 0.25) return AppPalette.of(context).error;
    if (strength <= 0.5) return AppPalette.of(context).subtitle;
    if (strength <= 0.75) return AppPalette.of(context).onlineDot;
    return AppPalette.of(context).primary;
  }

  String _getStrengthLabel(double strength) {
    if (strength <= 0.25) return 'Weak';
    if (strength <= 0.5) return 'Fair';
    if (strength <= 0.75) return 'Good';
    return 'Strong (High Entropy)';
  }

  String? _validateEmail(String? v) {
    if (v == null || v.trim().isEmpty) return 'Enter your email';
    if (!RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(v.trim())) {
      return 'Invalid email address';
    }
    return null;
  }

  String? _validatePassword(String? v) {
    if (v == null || v.length < 6) return 'Minimum 6 characters';
    return null;
  }

  String? _validateConfirm(String? v) {
    if (v != _password.text) return 'Passwords do not match';
    return null;
  }

  String? _validateUsername(String? v) {
    if (v == null || v.trim().length < 3) return 'Minimum 3 characters';
    if (v.trim().length > 20) return 'Maximum 20 characters';
    return null;
  }

  Future<void> _submit() async {
    setState(() => _hasSubmittedOnce = true);
    if (!_formKey.currentState!.validate()) return;
    if (_loading) return; // Intent lock

    setState(() => _loading = true);
    try {
      final AuthRepo auth = ref.read(authRepoProvider);
      final cred = await auth.signUpWithEmail(
        email: _email.text.trim(),
        password: _password.text.trim(),
      );

      // Create user document in Firestore
      final String uid = cred.user!.uid;
      final String shareCode = UserRepo.generateUniqueId();
      await ref.read(userRepoProvider).createOrUpdateUser(
            uid: uid,
            data: <String, dynamic>{
              'uid': uid,
              'shareCode': shareCode,
              'displayName': _username.text.trim(),
              'email': _email.text.trim(),
              'photoUrl': null,
              'status': 'new account',
              'createdAt': FieldValue.serverTimestamp(),
              'lastActiveAt': FieldValue.serverTimestamp(),
              'rand': (DateTime.now().microsecondsSinceEpoch % 1000000) /
                  1000000.0,
              'isReported': false,
              'reportCount': 0,
            },
          );

      // Send verification email
      await auth.sendVerificationEmail();

      if (!mounted) return;
      context.go('/verify');
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(RequestErrorService.messageFor(e))),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final double passwordStrength = _calculatePasswordStrength(_password.text);

    return Scaffold(
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Form(
                key: _formKey,
                autovalidateMode: _hasSubmittedOnce
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // ── Logo ──
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: AppPalette.of(context).primary.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.person_add_rounded,
                        size: 38,
                        color: AppPalette.of(context).primary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Create Account',
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Join RandomChat today',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 32),

                    // ── Username ──
                    TextFormField(
                      controller: _username,
                      focusNode: _usernameFocus,
                      decoration: InputDecoration(
                        labelText: 'Username',
                        hintText: 'Choose a display name',
                        prefixIcon: Icon(Icons.person_outline,
                            color: AppPalette.of(context).subtitle),
                      ),
                      textInputAction: TextInputAction.next,
                      validator: _validateUsername,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 14),

                    // ── Email ──
                    TextFormField(
                      controller: _email,
                      focusNode: _emailFocus,
                      decoration: InputDecoration(
                        labelText: 'Email Address',
                        hintText: 'Enter your email',
                        prefixIcon: Icon(Icons.email_outlined,
                            color: AppPalette.of(context).subtitle),
                      ),
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      validator: _validateEmail,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 14),

                    // ── Password with Live Strength Meter ──
                    TextFormField(
                      controller: _password,
                      focusNode: _passwordFocus,
                      enableInteractiveSelection: true, // Never disable paste
                      decoration: InputDecoration(
                        labelText: 'Password',
                        hintText: 'At least 6 characters',
                        prefixIcon: Icon(Icons.lock_outline,
                            color: AppPalette.of(context).subtitle),
                        suffixIcon: IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: AppPalette.of(context).subtitle,
                          ),
                          onPressed: () =>
                              setState(() => _obscure = !_obscure),
                        ),
                      ),
                      obscureText: _obscure,
                      textInputAction: TextInputAction.next,
                      validator: _validatePassword,
                      style: Theme.of(context).textTheme.bodyLarge,
                      onChanged: (_) => setState(() {}),
                    ),

                    // Password Strength Bar
                    if (_password.text.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: passwordStrength,
                          minHeight: 4,
                          backgroundColor: AppPalette.of(context).surfaceVariant,
                          color: _getStrengthColor(context, passwordStrength),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          _getStrengthLabel(passwordStrength),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _getStrengthColor(context, passwordStrength),
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 14),

                    // ── Confirm password ──
                    TextFormField(
                      controller: _confirm,
                      focusNode: _confirmFocus,
                      enableInteractiveSelection: true,
                      decoration: InputDecoration(
                        labelText: 'Confirm Password',
                        hintText: 'Re-enter your password',
                        prefixIcon: Icon(Icons.lock_outline,
                            color: AppPalette.of(context).subtitle),
                      ),
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      validator: _validateConfirm,
                      style: Theme.of(context).textTheme.bodyLarge,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 28),

                    // ── Create account button (Zero layout shift with locked height) ──
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _loading ? null : _submit,
                        child: _loading
                            ? SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: AppPalette.of(context).onPrimary,
                                ),
                              )
                            : const Text('Create Account'),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── Switch to sign‑in ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          'Already have an account? ',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        GestureDetector(
                          onTap: () => context.go('/login'),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 8),
                            child: Text(
                              'Sign In',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall!
                                  .copyWith(
                                    color: AppPalette.of(context).primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
