import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/data/repositories/user_repo.dart';
import 'package:randomchat/core/services/ad_service.dart';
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

    bool isAdLoading = false;

    await showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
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
                        '5 chats each day. Watch a video for 3 more.',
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
                          Icons.bolt_rounded,
                          color: AppPalette.of(context).primary,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '+3 chats',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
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
                  child: const Text('Cancel'),
                ),
                ElevatedButton.icon(
                  icon: isAdLoading
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppPalette.of(context).onPrimary,
                          ),
                        )
                      : const Icon(Icons.video_collection_rounded, size: 18),
                  label: const Text('Watch video · +3'),
                  onPressed: isAdLoading
                      ? null
                      : () async {
                          setDialogState(() => isAdLoading = true);

                          final shown = await AdService().showRewardedAd(
                            onUserEarnedReward: () async {
                              await ref
                                  .read(userRepoProvider)
                                  .addBonusChats(myUid, 3);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('3 chats added.'),
                                    duration: Duration(seconds: 3),
                                  ),
                                );
                                onRewardGranted?.call();
                              }
                            },
                            onAdDismissed: () {
                              if (dialogCtx.mounted) {
                                Navigator.pop(dialogCtx);
                              }
                            },
                            onAdFailedToShow: (error) {
                              if (dialogCtx.mounted) {
                                setDialogState(() => isAdLoading = false);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Could not play the video. Try again.',
                                    ),
                                  ),
                                );
                              }
                            },
                          );

                          if (!shown && dialogCtx.mounted) {
                            setDialogState(() => isAdLoading = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Video unavailable. Try again later.',
                                ),
                              ),
                            );
                          }
                        },
                ),
              ],
            );
          },
        );
      },
    );
  }
}
