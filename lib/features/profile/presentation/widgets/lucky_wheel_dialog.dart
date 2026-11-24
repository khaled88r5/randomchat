import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/data/repositories/user_repo.dart';
import 'package:randomchat/core/services/ad_service.dart';
import 'package:randomchat/core/services/haptic_service.dart';
import 'package:randomchat/core/theme.dart';

class LuckyWheelDialog extends ConsumerStatefulWidget {
  const LuckyWheelDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (_) => const LuckyWheelDialog(),
    );
  }

  @override
  ConsumerState<LuckyWheelDialog> createState() => _LuckyWheelDialogState();
}

class _LuckyWheelDialogState extends ConsumerState<LuckyWheelDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late Animation<double> _anim;
  final List<int> _rewards = [1, 2, 3, 5, 2, 4];
  bool _isSpinning = false;
  int? _wonReward;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.decelerate);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _spinWheel() async {
    if (_isSpinning) return;
    HapticService.medium(ref);

    final String? uid = ref.read(authRepoProvider).currentUser?.uid;
    if (uid == null) return;

    // Check if ad should be shown before spin
    await AdService().showRewardedAd(
      onUserEarnedReward: () {},
      onAdDismissed: () => _executeSpin(uid),
      onAdFailedToShow: (_) => _executeSpin(uid),
    );
  }

  void _executeSpin(String uid) {
    if (!mounted) return;
    setState(() => _isSpinning = true);

    final Random rnd = Random();
    final int selectedIndex = rnd.nextInt(_rewards.length);
    final double targetRotation =
        5 * 2 * pi + (selectedIndex * (2 * pi / _rewards.length));

    _anim = Tween<double>(begin: 0, end: targetRotation).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.decelerate),
    );

    _ctrl.forward(from: 0).then((_) async {
      final reward = _rewards[selectedIndex];
      HapticService.heavy(ref);
      await ref.read(userRepoProvider).recordLuckySpin(uid, reward);

      if (mounted) {
        setState(() {
          _isSpinning = false;
          _wonReward = reward;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: AppPalette.of(context).surface,
      title: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.casino_rounded, color: AppPalette.of(context).primary, size: 28),
          SizedBox(width: 10),
          Text(
            'Daily Lucky Wheel',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Spin the wheel to win bonus chat credits!',
            style: TextStyle(fontSize: 13, color: AppPalette.of(context).subtitle),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),

          // ── Pointer Arrow ──
          Icon(
            Icons.arrow_drop_down_rounded,
            size: 40,
            color: AppPalette.of(context).primary,
          ),

          // ── Wheel Graphic ──
          AnimatedBuilder(
            animation: _anim,
            builder: (context, child) {
              return Transform.rotate(
                angle: _anim.value,
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppPalette.of(context).surfaceVariant,
                    border: Border.all(color: AppPalette.of(context).primary, width: 4),
                    boxShadow: [
                      BoxShadow(
                        color: AppPalette.of(context).primary.withValues(alpha: 0.3),
                        blurRadius: 16,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      for (int i = 0; i < _rewards.length; i++)
                        Transform.rotate(
                          angle: i * (2 * pi / _rewards.length),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Text(
                                '+${_rewards[i]}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppPalette.of(context).primary,
                        ),
                        child: const Icon(
                          Icons.star_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: 20),

          if (_wonReward != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: AppPalette.of(context).primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '🎉 You won +$_wonReward Bonus Chats!',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppPalette.of(context).primary,
                  fontSize: 15,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
      actions: [
        if (_wonReward != null)
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Claim Reward'),
          )
        else
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: _isSpinning ? null : () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isSpinning ? null : _spinWheel,
                  icon: _isSpinning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Spin'),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
