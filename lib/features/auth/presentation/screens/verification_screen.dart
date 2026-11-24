import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/core/theme.dart';
import 'package:randomchat/core/services/request_error_service.dart';

class VerificationScreen extends ConsumerStatefulWidget {
  const VerificationScreen({super.key});

  @override
  ConsumerState<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends ConsumerState<VerificationScreen>
    with SingleTickerProviderStateMixin {
  bool _checking = false;
  int _cooldown = 0;
  Timer? _cooldownTimer;
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _startCooldown() {
    setState(() => _cooldown = 60);
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _cooldown--;
        if (_cooldown <= 0) timer.cancel();
      });
    });
  }

  Future<void> _resendEmail() async {
    if (_cooldown > 0) return;
    try {
      await ref.read(authRepoProvider).sendVerificationEmail();
      _startCooldown();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Verification email sent!')));
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(RequestErrorService.messageFor(e))),
      );
    }
  }

  Future<void> _checkVerified() async {
    setState(() => _checking = true);
    try {
      final bool verified = await ref
          .read(authRepoProvider)
          .checkEmailVerified();
      if (!mounted) return;
      if (verified) {
        context.go('/chats');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Email not verified yet. Check your inbox and click the link.',
            ),
          ),
        );
      }
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(RequestErrorService.messageFor(e))),
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? email = ref.read(authRepoProvider).currentUser?.email;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // ── Animated mail icon ──
                ScaleTransition(
                  scale: _pulseAnim,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      color: AppPalette.of(context).primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.mark_email_unread_rounded,
                      size: 48,
                      color: AppPalette.of(context).primary,
                    ),
                  ),
                ),
                const SizedBox(height: 28),

                Text(
                  'Verify Your Email',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  'We sent a verification link to',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AppPalette.of(context).subtitle),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  email ?? '—',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppPalette.of(context).primary,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 36),

                // ── I've verified button ──
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _checking ? null : _checkVerified,
                    child: _checking
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: AppPalette.of(context).onPrimary,
                            ),
                          )
                        : const Text("I've Verified My Email"),
                  ),
                ),
                const SizedBox(height: 14),

                // ── Resend button ──
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _cooldown > 0 ? null : _resendEmail,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppPalette.of(context).primary,
                      side: BorderSide(
                        color: _cooldown > 0
                            ? AppPalette.of(context).outline
                            : AppPalette.of(context).primary,
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      _cooldown > 0
                          ? 'Resend in ${_cooldown}s'
                          : 'Resend Email',
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // ── Sign out / go back ──
                TextButton(
                  onPressed: () async {
                    final router = GoRouter.of(context);
                    await ref.read(authRepoProvider).signOut();
                    if (!mounted) return;
                    router.go('/login');
                  },
                  child: const Text('Use a different account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
