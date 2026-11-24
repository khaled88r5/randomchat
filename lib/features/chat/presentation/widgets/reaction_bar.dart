import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:randomchat/core/services/haptic_service.dart';
import 'package:randomchat/core/theme.dart';

class ReactionBar extends ConsumerWidget {
  final Function(String emoji) onReactionSelected;

  const ReactionBar({
    super.key,
    required this.onReactionSelected,
  });

  static const List<String> emojis = ['❤️', '😂', '👍', '🔥', '😮', '😢'];

  static void show(BuildContext context, WidgetRef ref, Function(String emoji) onSelect) {
    showDialog(
      context: context,
      barrierColor: Colors.black38,
      builder: (ctx) => Center(
        child: Material(
          color: Colors.transparent,
          child: ReactionBar(
            onReactionSelected: (emoji) {
              Navigator.pop(ctx);
              onSelect(emoji);
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppPalette.of(context).surface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppPalette.of(context).outline, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 16,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: emojis.map((emoji) {
          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              HapticService.selection(ref);
              onReactionSelected(emoji);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                emoji,
                style: const TextStyle(fontSize: 26),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
