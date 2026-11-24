import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'voice_note_player_widget.dart';
import 'package:randomchat/core/theme.dart';
import 'package:randomchat/core/theme_settings.dart';

class ChatBubble extends ConsumerStatefulWidget {
  final String text;
  final String? mediaUrl;
  final String? audioUrl;
  final int? audioDuration;
  final bool isMine;
  final DateTime? timestamp;
  final bool showTail;
  final bool isSeen;
  final VoidCallback? onDeleteMedia;
  final Map<String, dynamic>? reactions;
  final VoidCallback? onReact;
  final VoidCallback? onLongPress;
  final bool isEdited;
  final bool isDeleted;
  final Map<String, dynamic>? replyTo;

  const ChatBubble({
    super.key,
    required this.text,
    this.mediaUrl,
    this.audioUrl,
    this.audioDuration,
    required this.isMine,
    this.timestamp,
    this.showTail = true,
    this.isSeen = false,
    this.onDeleteMedia,
    this.reactions,
    this.onReact,
    this.onLongPress,
    this.isEdited = false,
    this.isDeleted = false,
    this.replyTo,
  });

  @override
  ConsumerState<ChatBubble> createState() => _ChatBubbleState();
}

class _ChatBubbleState extends ConsumerState<ChatBubble> {
  bool _isPhotoRevealed = false;

  @override
  void initState() {
    super.initState();
    // Mine photos are revealed by default
    _isPhotoRevealed = widget.isMine;
  }

  String _formatTime() {
    if (widget.timestamp == null) return '';
    return DateFormat.Hm().format(widget.timestamp!);
  }

  void _showFullScreenImage(BuildContext context, Uint8List imageBytes) {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogCtx) => GestureDetector(
        onTap: () => Navigator.pop(dialogCtx),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: Image.memory(
                imageBytes,
                fit: BoxFit.contain,
              ),
            ),
            Positioned(
              top: MediaQuery.of(context).padding.top + 16,
              right: 16,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onDeleteMedia != null)
                    IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: Theme.of(context).colorScheme.error,
                        size: 28,
                      ),
                      tooltip: 'Delete photo',
                      onPressed: () {
                        Navigator.pop(dialogCtx);
                        widget.onDeleteMedia!();
                      },
                    ),
                  IconButton(
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    icon: const Icon(Icons.close_rounded,
                        color: Colors.white, size: 28),
                    onPressed: () => Navigator.pop(dialogCtx),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeSettings = ref.watch(themeSettingsProvider);
    final AppPalette palette = AppPalette.of(context);

    if (widget.isDeleted) {
      return Align(
        alignment: widget.isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75,
          ),
          margin: EdgeInsets.only(
            top: 2,
            bottom: 2,
            left: widget.isMine ? 48 : 8,
            right: widget.isMine ? 8 : 48,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: palette.surfaceVariant.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: palette.outline.withValues(alpha: 0.15),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.block_rounded,
                size: 14,
                color: palette.subtitle.withValues(alpha: 0.6),
              ),
              const SizedBox(width: 6),
              Text(
                'This message was deleted',
                style: TextStyle(
                  color: palette.subtitle.withValues(alpha: 0.7),
                  fontSize: 13,
                  fontStyle: FontStyle.italic,
                ),
              ),
              if (widget.timestamp != null) ...[
                const SizedBox(width: 8),
                Text(
                  _formatTime(),
                  style: TextStyle(
                    color: palette.subtitle.withValues(alpha: 0.5),
                    fontSize: 10,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    final Color sentBubbleColor = themeSettings.accentColor == null
        ? palette.sentBubble
        : Color.alphaBlend(
            themeSettings.accentColor!.withValues(alpha: 0.22),
            palette.sentBubble,
          );

    Uint8List? imageBytes;
    if (widget.mediaUrl != null && widget.mediaUrl!.isNotEmpty) {
      try {
        final cleanBase64 = widget.mediaUrl!.contains(',')
            ? widget.mediaUrl!.split(',').last
            : widget.mediaUrl!;
        imageBytes = base64Decode(cleanBase64.trim());
      } catch (_) {}
    }

    final bool hasImage = imageBytes != null;
    final bool hasText = widget.text.trim().isNotEmpty;

    // Reactions count map
    final Map<String, String> reactionMap = widget.reactions != null
        ? Map<String, String>.from(widget.reactions!)
        : {};
    final List<String> emojiList = reactionMap.values.toList();

    return Align(
      alignment: widget.isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onDoubleTap: widget.onReact,
        onLongPress: widget.onLongPress ?? widget.onReact,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75,
          ),
          margin: EdgeInsets.only(
            top: 2,
            bottom: reactionMap.isNotEmpty ? 12 : 2,
            left: widget.isMine ? 48 : 8,
            right: widget.isMine ? 8 : 48,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                key: const ValueKey('chat-message-bubble'),
                padding: EdgeInsets.symmetric(
                  horizontal: hasImage ? 4 : 12,
                  vertical: hasImage ? 4 : 8,
                ),
                decoration: BoxDecoration(
                  color: widget.isMine
                      ? sentBubbleColor
                      : palette.receivedBubble,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(widget.isMine || !widget.showTail ? 16 : 4),
                    bottomRight: Radius.circular(!widget.isMine || !widget.showTail ? 16 : 4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // Quoted Reply preview card
                    if (widget.replyTo != null) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: palette.surfaceContainer.withValues(
                            alpha: 0.92,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border(
                            left: BorderSide(
                              color: widget.isMine
                                  ? palette.primary
                                  : palette.primary,
                              width: 3.5,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (widget.replyTo!['senderName'] as String?) ?? 'User',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: widget.isMine
                                    ? palette.onSurface
                                    : palette.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              (widget.replyTo!['text'] as String?) ??
                                  (widget.replyTo!['mediaUrl'] != null ? 'Photo' : ''),
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.onSurface.withValues(
                                  alpha: 0.8,
                                ),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                    // Voice Note Content
                    if (widget.audioUrl != null && widget.audioUrl!.isNotEmpty) ...[
                      VoiceNotePlayerWidget(
                        audioUrl: widget.audioUrl!,
                        isMine: widget.isMine,
                        durationSeconds: widget.audioDuration,
                      ),
                    ],

                    // Image content with privacy blur overlay and delete button
                    if (hasImage) ...[
                      Stack(
                        children: [
                          GestureDetector(
                            onTap: () {
                              if (!_isPhotoRevealed) {
                                setState(() => _isPhotoRevealed = true);
                              } else {
                                _showFullScreenImage(context, imageBytes!);
                              }
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: 280,
                                  maxWidth: MediaQuery.of(context).size.width * 0.72,
                                ),
                                child: Stack(
                                  children: [
                                    Image.memory(
                                      imageBytes,
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                      cacheWidth: 600,
                                      errorBuilder: (_, __, ___) => Container(
                                        height: 120,
                                        color: palette.surfaceVariant,
                                        child: Center(
                                          child: Icon(
                                            Icons.broken_image_rounded,
                                            color: palette.subtitle,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (!_isPhotoRevealed) ...[
                                      Positioned.fill(
                                        child: BackdropFilter(
                                          filter: ImageFilter.blur(
                                              sigmaX: 18, sigmaY: 18),
                                          child: Container(
                                            color: Colors.black45,
                                            child: const Center(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.visibility_off_rounded,
                                                    color: Colors.white,
                                                    size: 28,
                                                  ),
                                                  SizedBox(height: 6),
                                                  Text(
                                                    'Sensitive Photo\nTap to reveal',
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (widget.onDeleteMedia != null)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: widget.onDeleteMedia,
                                  child: const SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: Center(
                                      child: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 20,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (hasText) const SizedBox(height: 6),
                    ],

                    // Message text
                    if (hasText)
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: hasImage ? 8 : 0,
                          vertical: hasImage ? 2 : 0,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          widthFactor: 1,
                          child: Text(
                            widget.text,
                            style: TextStyle(
                              color: palette.onSurface,
                              fontSize: 15,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ),

                    const SizedBox(height: 2),

                    // Timestamp and Sent/Seen indicator with tabular numbers
                    Padding(
                      padding: EdgeInsets.only(
                        right: hasImage ? 6 : 0,
                        bottom: hasImage ? 4 : 0,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          if (widget.timestamp != null)
                            Text(
                              _formatTime(),
                              style: TextStyle(
                                color: palette.subtitle.withValues(
                                  alpha: 0.75,
                                ),
                                fontSize: 11,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          if (widget.isEdited) ...[
                            const SizedBox(width: 4),
                            Text(
                              'edited',
                              style: TextStyle(
                                color: palette.subtitle.withValues(
                                  alpha: 0.75,
                                ),
                                fontSize: 10,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                          if (widget.isMine) ...[
                            const SizedBox(width: 4),
                            if (widget.isSeen)
                              Icon(
                                Icons.check_circle_rounded,
                                size: 13,
                                color: palette.primary,
                              )
                            else
                              Icon(
                                Icons.check_rounded,
                                size: 14,
                                color: palette.subtitle.withValues(
                                  alpha: 0.8,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── Emoji Reaction Pill ──
              if (emojiList.isNotEmpty)
                Positioned(
                  bottom: -10,
                  right: widget.isMine ? 8 : null,
                  left: widget.isMine ? null : 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: palette.outline,
                        width: 0.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      emojiList.take(3).join(' '),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
