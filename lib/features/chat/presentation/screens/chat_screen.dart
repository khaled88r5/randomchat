import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:shimmer/shimmer.dart';
import 'package:randomchat/core/providers.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/data/repositories/chat_repo.dart';
import 'package:randomchat/core/presence.dart';
import 'package:randomchat/core/theme.dart';
import 'package:randomchat/features/chat/presentation/widgets/chat_bubble.dart';
import 'package:randomchat/shared/presentation/widgets/user_avatar.dart';
import 'package:randomchat/shared/presentation/widgets/ad_banner_widget.dart';
import 'package:randomchat/features/chat/presentation/widgets/reaction_bar.dart';
import 'package:randomchat/features/chat/presentation/widgets/swipe_to_reply.dart';
import 'package:randomchat/features/chat/presentation/widgets/voice_recorder_widget.dart';
import 'package:randomchat/core/services/notification_service.dart';
import 'package:randomchat/core/services/haptic_service.dart';
import 'package:randomchat/core/services/request_error_service.dart';
import 'package:randomchat/core/theme_settings.dart';
import 'package:randomchat/features/chat/domain/mini_game_prompts.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final String chatId;
  const ChatScreen({super.key, required this.chatId});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _hasText = false;
  bool _isSendingMedia = false;
  bool _isRecordingVoice = false;
  Timer? _typingTimer;
  Timer? _typingRefreshTimer;
  bool _typingActive = false;
  Future<void> _typingWriteQueue = Future<void>.value();
  Map<String, dynamic>? _replyTarget;
  String? _editingMessageId;
  DateTime? _editingMessageCreatedAt;
  String? _originalEditingText;
  bool _isSavingEdit = false;
  PromptLanguage _promptLanguage = PromptLanguage.english;
  final MiniGamePromptSelector _gamePromptSelector = MiniGamePromptSelector();

  Timestamp? _parseTimestamp(dynamic val) {
    if (val is Timestamp) return val;
    if (val is String) {
      final dt = DateTime.tryParse(val);
      if (dt != null) return Timestamp.fromDate(dt);
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _input.addListener(_updateTypingState);

    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      NotificationService().currentActiveChatId = widget.chatId;
      _markAsReadIfResumed();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      NotificationService().currentActiveChatId = widget.chatId;
      _markAsReadIfResumed();
      _updateTypingState();
    } else {
      // User left app, minimized, or locked screen -> clear active chat & typing status
      if (NotificationService().currentActiveChatId == widget.chatId) {
        NotificationService().currentActiveChatId = null;
      }
      _clearTypingStatus();
    }
  }

  void _clearTypingStatus() {
    _typingTimer?.cancel();
    _typingRefreshTimer?.cancel();
    _typingRefreshTimer = null;
    if (!_typingActive) return;
    _typingActive = false;
    _queueTypingStatus(false);
  }

  void _queueTypingStatus(bool isTyping) {
    final String? myUid = ref.read(authRepoProvider).currentUser?.uid;
    if (myUid == null) return;
    final chatRepo = ref.read(chatRepoProvider);
    _typingWriteQueue = _typingWriteQueue.then((_) async {
      try {
        await chatRepo.setTypingStatus(
          chatId: widget.chatId,
          uid: myUid,
          isTyping: isTyping,
        );
      } catch (error, stackTrace) {
        debugPrint('Failed to update typing status: $error\n$stackTrace');
      }
    });
  }

  void _markAsReadIfResumed() {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      final String? uid = ref.read(authRepoProvider).currentUser?.uid;
      if (uid != null) {
        ref.read(chatRepoProvider).markAsRead(chatId: widget.chatId, uid: uid);
      }
    }
  }

  void _updateTypingState() {
    final String text = _input.text.trim();
    final bool hasContent = text.isNotEmpty;
    if (hasContent != _hasText) setState(() => _hasText = hasContent);

    final String? myUid = ref.read(authRepoProvider).currentUser?.uid;
    if (myUid == null) return;

    final bool isAppResumed =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    final bool isInActiveChat =
        NotificationService().currentActiveChatId == widget.chatId;

    _typingTimer?.cancel();

    if (hasContent && isAppResumed && isInActiveChat) {
      if (!_typingActive) {
        _typingActive = true;
        _queueTypingStatus(true);
      }
      _typingRefreshTimer ??= Timer.periodic(const Duration(seconds: 4), (_) {
        if (_typingActive &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed &&
            NotificationService().currentActiveChatId == widget.chatId &&
            mounted &&
            ModalRoute.of(context)?.isCurrent == true) {
          _queueTypingStatus(true);
        } else {
          _clearTypingStatus();
        }
      });
      _typingTimer = Timer(const Duration(seconds: 3), () {
        _clearTypingStatus();
      });
    } else {
      _clearTypingStatus();
    }
  }

  void _insertPrompt(String prompt) {
    HapticService.light(ref);
    _input.text = prompt;
    _input.selection = TextSelection.fromPosition(
      TextPosition(offset: _input.text.length),
    );
  }

  void _showGamesSheet() {
    HapticService.selection(ref);
    PromptLanguage language = _promptLanguage;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppPalette.of(context).surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final bool isArabic = language == PromptLanguage.arabic;
          final AppPalette palette = AppPalette.of(context);
          final TextDirection direction = isArabic
              ? TextDirection.rtl
              : TextDirection.ltr;
          const List<MiniGame> games = MiniGame.values;
          const List<IconData> icons = [
            Icons.chat_bubble_outline_rounded,
            Icons.compare_arrows_rounded,
            Icons.question_answer_outlined,
            Icons.lightbulb_outline_rounded,
          ];

          String titleForGame(MiniGame game) => switch ((isArabic, game)) {
            (true, MiniGame.conversationStarter) => 'بداية كلام',
            (true, MiniGame.wouldYouRather) => 'تختار إيه؟',
            (true, MiniGame.deepQuestion) => 'سؤال أعمق',
            (true, MiniGame.quickTrivia) => 'معلومة سريعة',
            (false, MiniGame.conversationStarter) => 'Conversation starter',
            (false, MiniGame.wouldYouRather) => 'Would you rather?',
            (false, MiniGame.deepQuestion) => 'A deeper question',
            (false, MiniGame.quickTrivia) => 'Quick trivia',
          };

          String subtitleForGame(MiniGame game) => switch ((isArabic, game)) {
            (true, MiniGame.conversationStarter) => 'سؤال خفيف لبدء الحديث',
            (true, MiniGame.wouldYouRather) => 'اختاروا بين خيارين',
            (true, MiniGame.deepQuestion) => 'سؤال للتعارف أكثر',
            (true, MiniGame.quickTrivia) => 'سؤال معلومات عامّة',
            (false, MiniGame.conversationStarter) =>
              'A light way to get talking',
            (false, MiniGame.wouldYouRather) => 'Pick between two choices',
            (false, MiniGame.deepQuestion) => 'Get to know each other',
            (false, MiniGame.quickTrivia) => 'A little general knowledge',
          };

          return Directionality(
            textDirection: direction,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: palette.outline,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isArabic ? 'ألعاب خفيفة' : 'Mini games',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isArabic
                          ? 'اختار اللغة واكتشف سؤالًا عشوائيًا'
                          : 'Choose a language and get a random question',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('English'),
                          selected: !isArabic,
                          onSelected: (_) => setSheetState(() {
                            language = PromptLanguage.english;
                            _promptLanguage = language;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('العربية'),
                          selected: isArabic,
                          onSelected: (_) => setSheetState(() {
                            language = PromptLanguage.arabic;
                            _promptLanguage = language;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: games.length,
                        itemBuilder: (context, index) {
                          final MiniGame game = games[index];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(icons[index], color: palette.primary),
                            title: Text(titleForGame(game)),
                            subtitle: Text(subtitleForGame(game)),
                            trailing: Icon(
                              isArabic
                                  ? Icons.chevron_left_rounded
                                  : Icons.chevron_right_rounded,
                            ),
                            onTap: () {
                              final String prompt = _gamePromptSelector
                                  .next(game: game, language: language)
                                  .textFor(language);
                              Navigator.pop(sheetContext);
                              _insertPrompt(prompt);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clearTypingStatus();
    if (NotificationService().currentActiveChatId == widget.chatId) {
      NotificationService().currentActiveChatId = null;
    }
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _formatLastSeen(Timestamp? ts) {
    if (ts == null) return 'Offline';
    final DateTime lastActive = ts.toDate();
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(lastActive);

    if (diff.inSeconds < 60) {
      return 'Active now';
    } else if (diff.inMinutes == 1) {
      return '1m ago';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    } else if (diff.inHours == 1) {
      return '1h ago';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    } else {
      return DateFormat('dd/MM').format(lastActive);
    }
  }

  void _showDisappearingDialog(String chatId, int currentSeconds) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.timer_outlined, color: AppPalette.of(context).primary),
            SizedBox(width: 8),
            Text('Message timer'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                currentSeconds == 0
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: currentSeconds == 0
                    ? AppPalette.of(context).primary
                    : AppPalette.of(context).subtitle,
              ),
              title: const Text('Off'),
              onTap: () async {
                Navigator.pop(ctx);
                await ref
                    .read(chatRepoProvider)
                    .db
                    .collection('chats')
                    .doc(chatId)
                    .update({'disappearingSeconds': 0});
              },
            ),
            ListTile(
              leading: Icon(
                currentSeconds == 3600
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: currentSeconds == 3600
                    ? AppPalette.of(context).primary
                    : AppPalette.of(context).subtitle,
              ),
              title: const Text('1 Hour'),
              onTap: () async {
                Navigator.pop(ctx);
                await ref
                    .read(chatRepoProvider)
                    .db
                    .collection('chats')
                    .doc(chatId)
                    .update({'disappearingSeconds': 3600});
              },
            ),
            ListTile(
              leading: Icon(
                currentSeconds == 86400
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: currentSeconds == 86400
                    ? AppPalette.of(context).primary
                    : AppPalette.of(context).subtitle,
              ),
              title: const Text('24 Hours'),
              onTap: () async {
                Navigator.pop(ctx);
                await ref
                    .read(chatRepoProvider)
                    .db
                    .collection('chats')
                    .doc(chatId)
                    .update({'disappearingSeconds': 86400});
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showOptions({
    required String chatId,
    required String otherUid,
    required String otherName,
    required bool isBlocked,
    required bool allowMediaFromOther,
    required bool allowVoiceFromOther,
    required String myUid,
    int currentDisappearingSeconds = 0,
  }) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // Disappearing messages option
              ListTile(
                leading: Icon(
                  Icons.timer_outlined,
                  color: AppPalette.of(context).primary,
                ),
                title: const Text('Message timer'),
                subtitle: Text(
                  currentDisappearingSeconds == 3600
                      ? 'Delete after 1 hour'
                      : currentDisappearingSeconds == 86400
                      ? 'Delete after 24 hours'
                      : 'Off',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: AppPalette.of(context).subtitle,
                ),
                onTap: () {
                  Navigator.pop(context);
                  _showDisappearingDialog(chatId, currentDisappearingSeconds);
                },
              ),
              const Divider(height: 1),

              // Media switch option
              SwitchListTile(
                secondary: Icon(
                  allowMediaFromOther
                      ? Icons.image_rounded
                      : Icons.image_not_supported_outlined,
                  color: allowMediaFromOther
                      ? AppPalette.of(context).primary
                      : AppPalette.of(context).subtitle,
                ),
                title: Text('Photo sharing with $otherName'),
                value: allowMediaFromOther,
                onChanged: (val) async {
                  Navigator.pop(context);
                  await ref
                      .read(chatRepoProvider)
                      .setMediaPermission(
                        chatId: chatId,
                        targetUid: otherUid,
                        allowed: val,
                      );
                },
              ),
              const Divider(height: 1),

              // Voice switch option
              SwitchListTile(
                secondary: Icon(
                  allowVoiceFromOther
                      ? Icons.mic_rounded
                      : Icons.mic_off_outlined,
                  color: allowVoiceFromOther
                      ? AppPalette.of(context).primary
                      : AppPalette.of(context).subtitle,
                ),
                title: Text('Voice notes from $otherName'),
                value: allowVoiceFromOther,
                onChanged: (val) async {
                  Navigator.pop(context);
                  await ref
                      .read(chatRepoProvider)
                      .setVoicePermission(
                        chatId: chatId,
                        targetUid: otherUid,
                        allowed: val,
                      );
                },
              ),
              const Divider(height: 1),

              // Clear chat history
              ListTile(
                leading: Icon(
                  Icons.cleaning_services_outlined,
                  color: AppPalette.of(context).subtitle,
                ),
                title: const Text('Clear history'),
                subtitle: const Text('Delete messages for both people.'),
                onTap: () async {
                  Navigator.pop(context);
                  final bool? confirm = await showDialog<bool>(
                    context: this.context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Clear history?'),
                      content: const Text(
                        'This deletes all messages for both people.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppPalette.of(context).error,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Clear All'),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true) {
                    final msgs = await ref
                        .read(chatRepoProvider)
                        .db
                        .collection('chats')
                        .doc(chatId)
                        .collection('messages')
                        .get();
                    final batch = ref.read(chatRepoProvider).db.batch();
                    for (final m in msgs.docs) {
                      batch.delete(m.reference);
                    }
                    batch.update(
                      ref
                          .read(chatRepoProvider)
                          .db
                          .collection('chats')
                          .doc(chatId),
                      {'lastMessage': null},
                    );
                    await batch.commit();
                  }
                },
              ),
              const Divider(height: 1),

              // Delete chat
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: AppPalette.of(context).error,
                ),
                title: const Text('Delete chat'),
                subtitle: const Text('Remove this chat from your list.'),
                onTap: () async {
                  Navigator.pop(context);
                  final nav = Navigator.of(this.context);
                  await ref
                      .read(chatRepoProvider)
                      .deleteChat(chatId: chatId, uid: myUid);
                  nav.pop();
                },
              ),

              // Block/Unblock
              ListTile(
                leading: Icon(
                  isBlocked ? Icons.security_rounded : Icons.block_rounded,
                  color: isBlocked
                      ? AppPalette.of(context).primary
                      : AppPalette.of(context).error,
                ),
                title: Text(
                  isBlocked ? 'Unblock $otherName' : 'Block $otherName',
                ),
                subtitle: Text(
                  isBlocked
                      ? 'Allow messages again.'
                      : 'They can’t message or find you.',
                ),
                onTap: () async {
                  Navigator.pop(context);
                  if (isBlocked) {
                    await ref
                        .read(chatRepoProvider)
                        .unblockUser(
                          chatId: chatId,
                          myUid: myUid,
                          otherUid: otherUid,
                        );
                  } else {
                    await ref
                        .read(chatRepoProvider)
                        .blockUser(
                          chatId: chatId,
                          myUid: myUid,
                          otherUid: otherUid,
                        );
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmDeleteMedia(String messageId) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Media?'),
        content: const Text(
          'This will permanently delete this item for both you and the other person.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppPalette.of(context).error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref
          .read(chatRepoProvider)
          .deleteMessage(chatId: widget.chatId, messageId: messageId);
    }
  }

  void _startEditingMessage({
    required String messageId,
    required String currentText,
    required DateTime createdAt,
  }) {
    if (_isSavingEdit) return;

    final Duration age = DateTime.now().difference(createdAt);
    if (age >= const Duration(hours: 1) || age.isNegative) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Editing window has expired. Messages can only be edited within 1 hour.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _editingMessageId = messageId;
      _editingMessageCreatedAt = createdAt;
      _originalEditingText = currentText;
      _replyTarget = null;
      _input.text = currentText;
      _input.selection = TextSelection.fromPosition(
        TextPosition(offset: _input.text.length),
      );
    });
  }

  void _cancelEditing() {
    if (_isSavingEdit) return;
    setState(() {
      _editingMessageId = null;
      _editingMessageCreatedAt = null;
      _originalEditingText = null;
      _input.clear();
    });
  }

  Future<void> _saveEditedMessage() async {
    if (_editingMessageId == null || _editingMessageCreatedAt == null) return;
    if (_isSavingEdit) return; // Prevent duplicate clicks/submissions

    final String messageId = _editingMessageId!;
    final DateTime createdAt = _editingMessageCreatedAt!;
    final String originalText = _originalEditingText ?? '';
    final String newText = _input.text.trim();

    final Duration age = DateTime.now().difference(createdAt);
    if (age >= const Duration(hours: 1) || age.isNegative) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Editing window has expired. Changes cannot be saved. Your draft is preserved.'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    if (newText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Message cannot be empty.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // If unchanged, simply dismiss without a database write
    if (newText == originalText.trim()) {
      _cancelEditing();
      return;
    }

    // Set in-flight state without clearing the input draft
    setState(() => _isSavingEdit = true);

    try {
      await ref.read(chatRepoProvider).editMessageText(
        chatId: widget.chatId,
        messageId: messageId,
        newText: newText,
        createdAt: createdAt,
      ).timeout(const Duration(seconds: 15));

      // Server accepted edit -> clear draft and exit edit mode
      if (mounted) {
        setState(() {
          _isSavingEdit = false;
          _editingMessageId = null;
          _editingMessageCreatedAt = null;
          _originalEditingText = null;
          _input.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Message edited successfully.'),
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        setState(() => _isSavingEdit = false);
        final String message = (e.code == 'deadline-exceeded' || e.code == 'permission-denied')
            ? 'Editing rejected: 1-hour window expired or permission denied. Your draft is preserved.'
            : (e.message ?? 'Failed to edit message. Your draft is preserved.');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: AppPalette.of(context).error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on TimeoutException {
      if (mounted) {
        setState(() => _isSavingEdit = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Saving request timed out. Check your internet connection. Your draft is preserved.',
            ),
            backgroundColor: AppPalette.of(context).error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on FirebaseException catch (e) {
      // Server rejected -> keep draft in input for the user
      if (mounted) {
        setState(() => _isSavingEdit = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.code == 'permission-denied'
                  ? 'Editing rejected: 1-hour window expired or permission denied. Your draft is preserved.'
                  : RequestErrorService.messageFor(e),
            ),
            backgroundColor: AppPalette.of(context).error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      // Network/offline/unknown error -> keep draft in input
      if (mounted) {
        setState(() => _isSavingEdit = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to edit message: $e. Your draft is preserved.'),
            backgroundColor: AppPalette.of(context).error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _showMessageOptions({
    required String messageId,
    required String text,
    required String? mediaUrl,
    required String? audioUrl,
    required DateTime? createdAt,
    required bool isMine,
    required String otherName,
    required String? myUid,
    bool isDeleted = false,
  }) {
    if (isDeleted) return;

    final bool isTextOnly = (mediaUrl == null || mediaUrl.isEmpty) &&
        (audioUrl == null || audioUrl.isEmpty);
    final Duration? age =
        createdAt != null ? DateTime.now().difference(createdAt) : null;
    final bool canEdit = isMine &&
        isTextOnly &&
        age != null &&
        age < const Duration(hours: 1) &&
        !age.isNegative;

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              if (myUid != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      for (final emoji in ['❤️', '👍', '😂', '🔥', '😮', '😢'])
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            ref.read(chatRepoProvider).toggleReaction(
                              chatId: widget.chatId,
                              messageId: messageId,
                              uid: myUid,
                              emoji: emoji,
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(emoji, style: const TextStyle(fontSize: 26)),
                          ),
                        ),
                    ],
                  ),
                ),
              const Divider(),
              if (canEdit)
                ListTile(
                  leading: Icon(
                    Icons.edit_outlined,
                    color: AppPalette.of(context).primary,
                  ),
                  title: const Text('Edit message'),
                  subtitle: const Text('Allowed within 1 hour of sending'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _startEditingMessage(
                      messageId: messageId,
                      currentText: text,
                      createdAt: createdAt!,
                    );
                  },
                ),
              ListTile(
                leading: Icon(
                  Icons.reply_rounded,
                  color: AppPalette.of(context).subtitle,
                ),
                title: const Text('Reply'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  setState(() {
                    _replyTarget = {
                      'messageId': messageId,
                      'senderName': isMine ? 'You' : otherName,
                      'text': text,
                      'mediaUrl': mediaUrl,
                      'audioUrl': audioUrl,
                    };
                  });
                },
              ),
              if (text.trim().isNotEmpty)
                ListTile(
                  leading: Icon(
                    Icons.copy_rounded,
                    color: AppPalette.of(context).subtitle,
                  ),
                  title: const Text('Copy text'),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    await Clipboard.setData(ClipboardData(text: text));
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Copied to clipboard'),
                          duration: Duration(seconds: 2),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                ),
              if (isMine && (mediaUrl != null || audioUrl != null))
                ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: AppPalette.of(context).error,
                  ),
                  title: Text(
                    mediaUrl != null ? 'Delete photo' : 'Delete voice note',
                    style: TextStyle(color: AppPalette.of(context).error),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _confirmDeleteMedia(messageId);
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Future<void> _send(
    List<String> participants, {
    String? retryMessageId,
  }) async {
    final String text = _input.text.trim();
    if (text.isEmpty) return;
    final String? uid = ref.read(authRepoProvider).currentUser?.uid;
    if (uid == null) return;

    final ChatRepo chatRepo = ref.read(chatRepoProvider);
    final String messageId =
        retryMessageId ??
        chatRepo.db
            .collection('chats')
            .doc(widget.chatId)
            .collection('messages')
            .doc()
            .id;
    List<String> participantIds = participants;
    final reply = _replyTarget;
    try {
      if (participantIds.isEmpty) {
        final chatDoc = await chatRepo.db
            .collection('chats')
            .doc(widget.chatId)
            .get();
        participantIds = List<String>.from(
          (chatDoc.data()?['participants'] as List<dynamic>?) ?? [],
        );
      }
      if (participantIds.isEmpty) {
        throw StateError('Chat participants could not be loaded.');
      }

      await chatRepo.sendMessage(
        chatId: widget.chatId,
        senderId: uid,
        text: text,
        participants: participantIds,
        messageId: messageId,
        replyTo: reply,
      );
      if (!mounted) return;
      setState(() => _replyTarget = null);
      _input.clear();
      _clearTypingStatus();
    } on Object catch (error) {
      if (mounted) {
        RequestErrorService.show(
          context,
          error,
          onRetry: () => _send(participants, retryMessageId: messageId),
        );
      }
    }
  }

  Future<void> _sendVoiceNote({
    required String base64Audio,
    required int durationSeconds,
    required List<String> participants,
    required String? myUid,
    String? retryMessageId,
  }) async {
    if (myUid == null || !mounted) return;
    final reply = _replyTarget;
    final ChatRepo chatRepo = ref.read(chatRepoProvider);
    final String messageId =
        retryMessageId ??
        chatRepo.db
            .collection('chats')
            .doc(widget.chatId)
            .collection('messages')
            .doc()
            .id;
    setState(() => _isRecordingVoice = false);

    try {
      await chatRepo.sendMessage(
        chatId: widget.chatId,
        senderId: myUid,
        text: '',
        audioUrl: base64Audio,
        audioDuration: durationSeconds,
        participants: participants,
        messageId: messageId,
        replyTo: reply,
      );
      if (mounted) setState(() => _replyTarget = null);
    } on Object catch (error) {
      if (mounted) {
        RequestErrorService.show(
          context,
          error,
          onRetry: () => _sendVoiceNote(
            base64Audio: base64Audio,
            durationSeconds: durationSeconds,
            participants: participants,
            myUid: myUid,
            retryMessageId: messageId,
          ),
        );
      }
    }
  }

  Future<void> _pickAndSendImage({
    required bool canSendMedia,
    required List<String> participants,
    required String? myUid,
  }) async {
    if (myUid == null) return;

    if (!canSendMedia) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Photo sharing is off.'),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    final ImagePicker picker = ImagePicker();
    final XFile? picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 600,
      maxHeight: 600,
      imageQuality: 60,
    );
    if (picked == null || !mounted) return;

    setState(() => _isSendingMedia = true);
    try {
      final bytes = await picked.readAsBytes();
      final String base64Image =
          'data:image/jpeg;base64,${base64.encode(bytes)}';
      final String text = _input.text.trim();

      final reply = _replyTarget;
      final ChatRepo chatRepo = ref.read(chatRepoProvider);
      final String messageId = chatRepo.db
          .collection('chats')
          .doc(widget.chatId)
          .collection('messages')
          .doc()
          .id;

      await chatRepo.sendMessage(
        chatId: widget.chatId,
        senderId: myUid,
        text: text,
        mediaUrl: base64Image,
        participants: participants,
        messageId: messageId,
        replyTo: reply,
      );
      if (mounted) {
        setState(() => _replyTarget = null);
        _input.clear();
        _clearTypingStatus();
      }
    } on Object catch (error) {
      if (mounted) {
        RequestErrorService.show(context, error);
      }
    } finally {
      if (mounted) setState(() => _isSendingMedia = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? myUid = ref.read(authRepoProvider).currentUser?.uid;
    final messagesAsync = ref.watch(chatMessagesProvider(widget.chatId));
    final themeSettings = ref.watch(themeSettingsProvider);

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ref
          .read(chatRepoProvider)
          .db
          .collection('chats')
          .doc(widget.chatId)
          .snapshots(),
      builder: (context, chatSnap) {
        String otherName = 'Chat';
        String? otherPhoto;
        String otherUid = '';
        bool isBlockedByMe = false;
        bool isBlockedByOther = false;
        bool isDeleted = false;
        List<String> participants = [];
        bool allowMediaFromOther = false;
        bool canSendMedia = false;
        bool allowVoiceFromOther = false;
        bool canSendVoice = false;
        Map<String, dynamic>? chatData;

        if (chatSnap.hasData && chatSnap.data!.exists) {
          chatData = chatSnap.data!.data();
          if (chatData != null) {
            participants = List<String>.from(
              (chatData['participants'] as List<dynamic>?) ?? [],
            );
            final Map<String, dynamic> names =
                (chatData['participantNames'] as Map<String, dynamic>?) ?? {};
            final Map<String, dynamic> photos =
                (chatData['participantPhotos'] as Map<String, dynamic>?) ?? {};
            otherUid = participants.firstWhere(
              (uid) => uid != myUid,
              orElse: () => '',
            );
            otherName = (names[otherUid] as String?) ?? 'Unknown';
            otherPhoto = photos[otherUid] as String?;

            // Media permissions: default false
            allowMediaFromOther =
                (chatData['allowMedia_$otherUid'] as bool?) ?? false;
            canSendMedia = (chatData['allowMedia_$myUid'] as bool?) ?? false;

            // Voice permissions: default false
            allowVoiceFromOther =
                (chatData['allowVoice_$otherUid'] as bool?) ?? false;
            canSendVoice = (chatData['allowVoice_$myUid'] as bool?) ?? false;

            final List<dynamic> deletedBy = chatData['deletedBy'] ?? [];
            isDeleted = deletedBy.isNotEmpty;

            final List<dynamic> blockedBy = chatData['blockedBy'] ?? [];
            isBlockedByMe = blockedBy.contains(myUid);
            isBlockedByOther = blockedBy.contains(otherUid);
          }
        }

        final bool disableInput =
            isBlockedByMe || isBlockedByOther || isDeleted;
        String? bannerText;
        if (isBlockedByMe) {
          bannerText = 'Unblock to send messages.';
        } else if (isDeleted) {
          bannerText = 'Chat deleted.';
        }

        return Scaffold(
          appBar: AppBar(
            leadingWidth: 36,
            title: Row(
              children: <Widget>[
                UserAvatar(
                  photoUrl: otherPhoto,
                  displayName: otherName,
                  radius: 18,
                  showOnlineDot: false,
                  heroTag: 'chat_avatar',
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        otherName,
                        style: Theme.of(context).textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (otherUid.isNotEmpty)
                        Consumer(
                          builder: (context, ref, _) {
                            ref.watch(presenceClockProvider);
                            final otherUserDocAsync = ref.watch(
                              otherUserDocProvider(otherUid),
                            );
                            return otherUserDocAsync.when(
                              data: (doc) {
                                final data = doc.data();
                                final Timestamp? lastActive =
                                    data?['lastActiveAt'] as Timestamp?;
                                final bool isOnline = isUserOnline(lastActive);
                                final String statusText = isOnline
                                    ? 'Online'
                                    : _formatLastSeen(lastActive);
                                return Text(
                                  statusText,
                                  style: Theme.of(context).textTheme.bodySmall!
                                      .copyWith(
                                        color: isOnline
                                            ? AppPalette.of(context).onlineDot
                                            : AppPalette.of(context).subtitle,
                                        fontSize: 10,
                                      ),
                                );
                              },
                              loading: () => Text(
                                'Offline',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: AppPalette.of(context).subtitle,
                                ),
                              ),
                              error: (_, __) => Text(
                                'Offline',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: AppPalette.of(context).subtitle,
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
            actions: otherUid.isEmpty
                ? null
                : <Widget>[
                    Consumer(
                      builder: (context, ref, _) {
                        final currentUserDoc = ref
                            .watch(currentUserDocProvider)
                            .value;
                        final List<dynamic> blockedUids =
                            currentUserDoc?.data()?['blockedUids'] ?? [];
                        final bool isBlocked = blockedUids.contains(otherUid);

                        return IconButton(
                          icon: Icon(
                            Icons.info_outline_rounded,
                            color: AppPalette.of(context).subtitle,
                          ),
                          onPressed: () => _showOptions(
                            chatId: widget.chatId,
                            otherUid: otherUid,
                            otherName: otherName,
                            isBlocked: isBlocked,
                            allowMediaFromOther: allowMediaFromOther,
                            allowVoiceFromOther: allowVoiceFromOther,
                            myUid: myUid!,
                            currentDisappearingSeconds:
                                (chatData?['disappearingSeconds'] as num?)
                                    ?.toInt() ??
                                0,
                          ),
                        );
                      },
                    ),
                  ],
          ),
          body: isBlockedByOther
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.block_rounded,
                          size: 64,
                          color: AppPalette.of(
                            context,
                          ).error.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Chat unavailable.',
                          style: Theme.of(context).textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: <Widget>[
                    // ── Top Banner Ad ──
                    const AdBannerWidget(
                      margin: EdgeInsets.only(top: 4, bottom: 4),
                    ),

                    // ── Disappearing Notice Banner ──
                    if (((chatData?['disappearingSeconds'] as num?)?.toInt() ??
                            0) >
                        0)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 8,
                        ),
                        color: AppPalette.of(
                          context,
                        ).primary.withValues(alpha: 0.12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 14,
                              color: AppPalette.of(context).primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Disappearing messages active (${((chatData?['disappearingSeconds'] as num?)?.toInt() ?? 0) == 3600 ? "1 hour" : "24 hours"})',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppPalette.of(context).primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),

                    // ── Messages list ──
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (!kIsWeb && themeSettings.wallpaperPath != null)
                            Positioned.fill(
                              child: Image.file(
                                File(themeSettings.wallpaperPath!),
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          if (!kIsWeb && themeSettings.wallpaperPath != null)
                            Positioned.fill(
                              child: ColoredBox(
                                color: Colors.black.withValues(
                                  alpha: themeSettings.wallpaperDarkness,
                                ),
                              ),
                            ),
                          messagesAsync.when(
                            data: (snapshot) {
                              final int disappearingSec =
                                  (chatData?['disappearingSeconds'] as num?)
                                      ?.toInt() ??
                                  0;
                              var messageDocs = snapshot.docs;
                              if (disappearingSec > 0) {
                                final cutoff = DateTime.now().subtract(
                                  Duration(seconds: disappearingSec),
                                );
                                messageDocs = messageDocs.where((d) {
                                  final ts = _parseTimestamp(
                                    d.data()['createdAt'],
                                  );
                                  if (ts == null) return true;
                                  return ts.toDate().isAfter(cutoff);
                                }).toList();
                              }

                              if (messageDocs.isEmpty) {
                                return Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        Icons.waving_hand_rounded,
                                        size: 48,
                                        color: AppPalette.of(
                                          context,
                                        ).primary.withValues(alpha: 0.4),
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Say hello',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall!
                                            .copyWith(fontSize: 16),
                                      ),
                                    ],
                                  ),
                                );
                              }

                              // Auto-mark as read only when app is actively resumed
                              _markAsReadIfResumed();

                              return ListView.builder(
                                controller: _scroll,
                                reverse: true,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 8,
                                ),
                                itemCount: messageDocs.length,
                                itemBuilder: (context, index) {
                                  final doc = messageDocs[index];
                                  final data = doc.data();
                                  final bool isMine = data['senderId'] == myUid;
                                  final String text =
                                      (data['text'] as String?) ?? '';
                                  final String? mediaUrl =
                                      data['mediaUrl'] as String?;
                                  final String? audioUrl =
                                      data['audioUrl'] as String?;
                                  final int? audioDuration =
                                      (data['audioDuration'] as num?)?.toInt();
                                  final Timestamp? ts =
                                      data['createdAt'] as Timestamp?;

                                  bool showTail = true;
                                  if (index > 0) {
                                    final prevData = snapshot.docs[index - 1]
                                        .data();
                                    if (prevData['senderId'] ==
                                        data['senderId']) {
                                      showTail = false;
                                    }
                                  }

                                  final bool isSeen =
                                      (data['seen'] as bool?) ?? false;
                                  final bool isEdited =
                                      (data['isEdited'] as bool?) ?? false;
                                  final bool isDeleted =
                                      (data['isDeleted'] as bool?) ?? false;
                                  final Map<String, dynamic>? reactions =
                                      data['reactions']
                                          as Map<String, dynamic>?;
                                  final Map<String, dynamic>? replyTo =
                                      data['replyTo'] as Map<String, dynamic>?;

                                  return SwipeToReply(
                                    key: ValueKey('reply_${doc.id}'),
                                    onReply: isDeleted
                                        ? () {}
                                        : () {
                                            setState(() {
                                              _replyTarget = {
                                                'messageId': doc.id,
                                                'senderName': isMine
                                                    ? 'You'
                                                    : otherName,
                                                'text': text,
                                                'mediaUrl': mediaUrl,
                                                'audioUrl': audioUrl,
                                              };
                                            });
                                          },
                                    child: ChatBubble(
                                      key: ValueKey(doc.id),
                                      text: text,
                                      mediaUrl: mediaUrl,
                                      audioUrl: audioUrl,
                                      audioDuration: audioDuration,
                                      isMine: isMine,
                                      isSeen: isSeen,
                                      isEdited: isEdited,
                                      isDeleted: isDeleted,
                                      timestamp: ts?.toDate().toLocal(),
                                      showTail: showTail,
                                      reactions: reactions,
                                      replyTo: replyTo,
                                      onReact: isDeleted
                                          ? null
                                          : () {
                                              if (myUid != null) {
                                                ReactionBar.show(context, ref, (
                                                  emoji,
                                                ) {
                                                  ref
                                                      .read(chatRepoProvider)
                                                      .toggleReaction(
                                                        chatId: widget.chatId,
                                                        messageId: doc.id,
                                                        uid: myUid,
                                                        emoji: emoji,
                                                      );
                                                });
                                              }
                                            },
                                      onLongPress: () => _showMessageOptions(
                                        messageId: doc.id,
                                        text: text,
                                        mediaUrl: mediaUrl,
                                        audioUrl: audioUrl,
                                        createdAt: ts?.toDate().toLocal(),
                                        isMine: isMine,
                                        otherName: otherName,
                                        myUid: myUid,
                                        isDeleted: isDeleted,
                                      ),
                                      onDeleteMedia: isDeleted
                                          ? null
                                          : ((mediaUrl != null || audioUrl != null)
                                              ? () => _confirmDeleteMedia(doc.id)
                                              : null),
                                    ),
                                  );
                                },
                              );
                            },
                            loading: () => _buildMessagesSkeleton(),
                            error: (error, _) => Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.cloud_off_outlined,
                                    color: AppPalette.of(context).error,
                                    size: 32,
                                  ),
                                  const SizedBox(height: 8),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                    ),
                                    child: Text(
                                      RequestErrorService.messageFor(error),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => ref.invalidate(
                                      chatMessagesProvider(widget.chatId),
                                    ),
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // ── Live Typing Indicator ──
                    if (chatData != null &&
                        ((chatData['isTyping_$otherUid'] as bool?) ?? false))
                      Consumer(
                        builder: (context, ref, _) {
                          ref.watch(presenceClockProvider);
                          final otherDoc = ref
                              .watch(otherUserDocProvider(otherUid))
                              .value;
                          final Timestamp? lastActive =
                              otherDoc?.data()?['lastActiveAt'] as Timestamp?;
                          final Timestamp? typingAt =
                              chatData?['typingAt_$otherUid'] as Timestamp?;
                          final bool isOnline = isUserOnline(lastActive);
                          final bool isTyping = isUserTyping(
                            isTyping:
                                (chatData?['isTyping_$otherUid'] as bool?) ??
                                false,
                            typingAt: typingAt,
                          );

                          if (!isOnline || !isTyping) {
                            return const SizedBox.shrink();
                          }

                          return Padding(
                            padding: const EdgeInsets.only(left: 16, bottom: 6),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.5,
                                    color: AppPalette.of(context).primary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '$otherName is typing...',
                                  style: TextStyle(
                                    color: AppPalette.of(context).primary,
                                    fontSize: 12,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                    // ── Replying Preview Banner ──
                    if (_replyTarget != null)
                      Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.of(context).surfaceVariant,
                          borderRadius: BorderRadius.circular(12),
                          border: Border(
                            left: BorderSide(
                              color: AppPalette.of(context).primary,
                              width: 4,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Replying to ${_replyTarget!['senderName']}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: AppPalette.of(context).primary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    (_replyTarget!['text'] as String?)
                                                ?.isNotEmpty ==
                                            true
                                        ? _replyTarget!['text']!
                                        : (_replyTarget!['audioUrl'] != null
                                              ? 'Voice note'
                                              : 'Photo'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppPalette.of(context).subtitle,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 36,
                              ),
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppPalette.of(context).subtitle,
                              ),
                              onPressed: () =>
                                  setState(() => _replyTarget = null),
                            ),
                          ],
                        ),
                      ),

                    // ── Edit Message Preview Banner ──
                    if (_editingMessageId != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.of(context).surfaceVariant.withValues(
                            alpha: 0.95,
                          ),
                          border: Border(
                            left: BorderSide(
                              color: AppPalette.of(context).primary,
                              width: 4,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (_isSavingEdit)
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppPalette.of(context).primary,
                                ),
                              )
                            else
                              Icon(
                                Icons.edit_rounded,
                                size: 18,
                                color: AppPalette.of(context).primary,
                              ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _isSavingEdit
                                        ? 'Saving message edit...'
                                        : 'Editing message',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: AppPalette.of(context).primary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _isSavingEdit
                                        ? 'Verifying server timestamp...'
                                        : 'Allowed within 1 hour of sending',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppPalette.of(context).subtitle,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Copy draft',
                              icon: Icon(
                                Icons.copy_rounded,
                                size: 16,
                                color: AppPalette.of(context).primary,
                              ),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _input.text));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Draft copied to clipboard.'),
                                    duration: Duration(seconds: 2),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              },
                            ),
                            if (!_isSavingEdit)
                              TextButton(
                                onPressed: _cancelEditing,
                                child: Text(
                                  'Cancel',
                                  style: TextStyle(
                                    color: AppPalette.of(context).error,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),

                    // ── Input bar / Voice Recorder / Banner ──
                    if (disableInput)
                      Container(
                        color: AppPalette.of(context).surface,
                        width: double.infinity,
                        padding: EdgeInsets.only(
                          left: 16,
                          right: 16,
                          top: 16,
                          bottom: MediaQuery.of(context).padding.bottom + 16,
                        ),
                        child: Center(
                          child: Text(
                            bannerText ?? 'Chat unavailable.',
                            style: Theme.of(context).textTheme.bodyMedium!
                                .copyWith(
                                  color: AppPalette.of(context).subtitle,
                                  fontWeight: FontWeight.w500,
                                ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    else if (_isRecordingVoice)
                      VoiceRecorderWidget(
                        onSendVoice: (base64Audio, duration) => _sendVoiceNote(
                          base64Audio: base64Audio,
                          durationSeconds: duration,
                          participants: participants,
                          myUid: myUid,
                        ),
                        onCancel: () =>
                            setState(() => _isRecordingVoice = false),
                      )
                    else
                      Container(
                        color: AppPalette.of(context).surface,
                        padding: EdgeInsets.only(
                          left: 8,
                          right: 8,
                          top: 8,
                          bottom: MediaQuery.of(context).padding.bottom + 8,
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppPalette.of(context).surfaceVariant,
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      icon: _isSendingMedia
                                          ? SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: AppPalette.of(
                                                  context,
                                                ).primary,
                                              ),
                                            )
                                          : Icon(
                                              canSendMedia
                                                  ? Icons.image_rounded
                                                  : Icons
                                                        .image_not_supported_outlined,
                                              color: canSendMedia
                                                  ? AppPalette.of(
                                                      context,
                                                    ).primary
                                                  : AppPalette.of(context)
                                                        .subtitle
                                                        .withValues(alpha: 0.4),
                                              size: 22,
                                            ),
                                      tooltip: canSendMedia
                                          ? 'Send photo'
                                          : 'Photo sharing off',
                                      onPressed: _isSendingMedia
                                          ? null
                                          : () => _pickAndSendImage(
                                              canSendMedia: canSendMedia,
                                              participants: participants,
                                              myUid: myUid,
                                            ),
                                    ),
                                    IconButton(
                                      constraints: const BoxConstraints(
                                        minWidth: 44,
                                        minHeight: 44,
                                      ),
                                      icon: Icon(
                                        Icons.casino_outlined,
                                        color: AppPalette.of(context).primary,
                                        size: 22,
                                      ),
                                      tooltip: 'Icebreakers',
                                      onPressed: _showGamesSheet,
                                    ),
                                    Expanded(
                                      child: TextField(
                                        controller: _input,
                                        decoration: InputDecoration(
                                          hintText: _editingMessageId != null
                                              ? 'Edit message...'
                                              : 'Message',
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 12,
                                          ),
                                        ),
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodyLarge,
                                        textCapitalization:
                                            TextCapitalization.sentences,
                                        maxLines: 4,
                                        minLines: 1,
                                        onSubmitted: (_) => _editingMessageId != null
                                            ? _saveEditedMessage()
                                            : _send(participants),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),

                            // Send OR Mic Record button
                            if (_hasText || _editingMessageId != null)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 46,
                                height: 46,
                                child: Material(
                                  color: AppPalette.of(context).primary,
                                  shape: const CircleBorder(),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () => _editingMessageId != null
                                        ? _saveEditedMessage()
                                        : _send(participants),
                                    child: Icon(
                                      _editingMessageId != null
                                          ? Icons.check_rounded
                                          : Icons.send_rounded,
                                      color: AppPalette.of(context).onPrimary,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              )
                            else
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 46,
                                height: 46,
                                child: Material(
                                  color: canSendVoice
                                      ? AppPalette.of(context).primary
                                      : AppPalette.of(context).surfaceVariant,
                                  shape: const CircleBorder(),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () {
                                      if (!canSendVoice) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Voice notes are off for this chat.',
                                            ),
                                            duration: const Duration(
                                              seconds: 3,
                                            ),
                                          ),
                                        );
                                      } else {
                                        setState(
                                          () => _isRecordingVoice = true,
                                        );
                                      }
                                    },
                                    child: Icon(
                                      canSendVoice
                                          ? Icons.mic_rounded
                                          : Icons.mic_off_outlined,
                                      color: canSendVoice
                                          ? AppPalette.of(context).onPrimary
                                          : AppPalette.of(
                                              context,
                                            ).subtitle.withValues(alpha: 0.4),
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildMessagesSkeleton() {
    return Shimmer.fromColors(
      baseColor: AppPalette.of(context).shimmerBase,
      highlightColor: AppPalette.of(context).shimmerHighlight,
      child: ListView(
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              width: 200,
              height: 44,
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 240,
              height: 60,
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              width: 140,
              height: 40,
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 180,
              height: 44,
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
