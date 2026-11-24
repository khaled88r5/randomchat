import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:randomchat/core/services/haptic_service.dart';
import 'package:randomchat/core/theme.dart';

/// A bounded Swipe-to-Reply wrapper that constrains horizontal drag offset (max 64dp)
/// and triggers haptic feedback and a reply callback when released past threshold.
class SwipeToReply extends ConsumerStatefulWidget {
  final Widget child;
  final VoidCallback onReply;
  final double maxSwipeDistance;

  const SwipeToReply({
    super.key,
    required this.child,
    required this.onReply,
    this.maxSwipeDistance = 64.0,
  });

  @override
  ConsumerState<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends ConsumerState<SwipeToReply> {
  double _dragOffset = 0.0;
  bool _hasTriggeredHaptic = false;

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    final double delta = details.primaryDelta ?? 0.0;
    if (delta > 0 || _dragOffset > 0) {
      setState(() {
        _dragOffset = (_dragOffset + delta).clamp(0.0, widget.maxSwipeDistance);
      });

      if (_dragOffset >= widget.maxSwipeDistance * 0.5 && !_hasTriggeredHaptic) {
        _hasTriggeredHaptic = true;
        HapticService.light(ref);
      }
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_dragOffset >= widget.maxSwipeDistance * 0.4) {
      widget.onReply();
    }
    setState(() {
      _dragOffset = 0.0;
      _hasTriggeredHaptic = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final double progress = (_dragOffset / widget.maxSwipeDistance).clamp(0.0, 1.0);

    return GestureDetector(
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      onHorizontalDragCancel: () {
        setState(() {
          _dragOffset = 0.0;
          _hasTriggeredHaptic = false;
        });
      },
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_dragOffset > 0)
            Positioned(
              left: 12,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: 0.6 + (progress * 0.4),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppPalette.of(context).primary.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.reply_rounded,
                      color: AppPalette.of(context).primary,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
          AnimatedContainer(
            duration: _dragOffset == 0 ? const Duration(milliseconds: 150) : Duration.zero,
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(_dragOffset, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
