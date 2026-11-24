import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/core/theme.dart';

class QuotaRewardDialog {
  static Future<void> show(
    BuildContext context,
    WidgetRef ref, {
    VoidCallback? onRewardGranted,
    String? title,
    String? description,
  }) async {
    final String? myUid = ref.read(authRepoProvider).currentUser?.uid;
    if (myUid == null) return;

    await showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppPalette.of(context).primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_circle_fill_rounded,
                  color: AppPalette.of(context).primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                title ?? 'Get 3 more chats',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                description ??
                    '5 chats each day (resets at UTC midnight). Bonus chat rewards are currently unavailable pending server-side verification.',
                style: TextStyle(
                  fontSize: 14,
                  color: AppPalette.of(context).subtitle,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppPalette.of(context).surfaceVariant,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: AppPalette.of(context).subtitle,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Reward system temporarily unavailable',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: AppPalette.of(context).onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Close'),
            ),
            const ElevatedButton(
              onPressed: null, // Visibly disabled pending verified server integration
              child: Text('Rewards unavailable'),
            ),
          ],
        );
      },
    );
  }
}
