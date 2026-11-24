import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cloud_firestore/cloud_firestore.dart'
    show Timestamp, FieldValue;
import 'package:intl/intl.dart';
import 'package:shimmer/shimmer.dart';
import 'package:randomchat/core/providers.dart';
import 'package:randomchat/core/presence.dart';
import 'package:randomchat/core/services/request_error_service.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/data/repositories/chat_repo.dart';
import 'package:randomchat/data/repositories/user_repo.dart';
import 'package:randomchat/core/theme.dart';
import 'package:randomchat/shared/presentation/widgets/user_avatar.dart';
import 'package:randomchat/shared/presentation/widgets/quota_reward_dialog.dart';

enum ChatFilter { all, sent, received, random, id }

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  ChatFilter _selectedFilter = ChatFilter.all;

  Timestamp? _parseTimestamp(dynamic val) {
    if (val is Timestamp) return val;
    if (val is String) {
      final dt = DateTime.tryParse(val);
      if (dt != null) return Timestamp.fromDate(dt);
    }
    return null;
  }

  String _formatTimestamp(Timestamp? ts) {
    if (ts == null) return '';
    final DateTime date = ts.toDate().toLocal();
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(date);

    if (diff.inDays == 0) {
      return DateFormat.Hm().format(date);
    } else if (diff.inDays == 1) {
      return 'Yesterday';
    } else if (diff.inDays < 7) {
      return DateFormat.E().format(date);
    } else {
      return DateFormat('dd/MM/yy').format(date);
    }
  }

  String _formatLastSeen(Timestamp? ts) {
    if (ts == null) return 'Offline';
    final DateTime lastActive = ts.toDate().toLocal();
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(lastActive);

    if (diff.inSeconds < 60) {
      return 'Seen just now';
    } else if (diff.inMinutes < 60) {
      return 'Seen ${diff.inMinutes}m ago';
    } else if (diff.inHours < 24) {
      return 'Seen ${diff.inHours}h ago';
    } else {
      return 'Seen ${DateFormat('dd/MM/yy').format(lastActive)}';
    }
  }

  void _showChatOptions({
    required BuildContext context,
    required WidgetRef ref,
    required String chatId,
    required String otherUid,
    required String otherName,
    required bool isBlocked,
    required String? myUid,
  }) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        final Color undoColor = AppPalette.of(context).primary;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: AppPalette.of(context).error,
                ),
                title: const Text('Delete Conversation'),
                subtitle: const Text(
                  'Remove from your list. You can discover each other again later.',
                ),
                onTap: () async {
                  Navigator.pop(context);
                  await ref
                      .read(chatRepoProvider)
                      .deleteChat(chatId: chatId, uid: myUid!);
                  if (mounted) {
                    ScaffoldMessenger.of(this.context).clearSnackBars();
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      SnackBar(
                        duration: const Duration(seconds: 5),
                        content: Text('Chat with $otherName deleted'),
                        action: SnackBarAction(
                          label: 'Undo',
                          textColor: undoColor,
                          onPressed: () async {
                            await ref
                                .read(chatRepoProvider)
                                .db
                                .collection('chats')
                                .doc(chatId)
                                .update({
                                  'deletedBy': FieldValue.arrayRemove([myUid]),
                                });
                          },
                        ),
                      ),
                    );
                  }
                },
              ),
              ListTile(
                leading: Icon(
                  isBlocked ? Icons.security_rounded : Icons.block_rounded,
                  color: isBlocked ? AppPalette.of(context).primary : AppPalette.of(context).error,
                ),
                title: Text(
                  isBlocked ? 'Unblock $otherName' : 'Block $otherName',
                ),
                subtitle: Text(
                  isBlocked
                      ? 'Allow them to chat and discover you.'
                      : 'They won\'t see you in Discover or be able to read/send messages.',
                ),
                onTap: () async {
                  Navigator.pop(context);
                  if (isBlocked) {
                    await ref
                        .read(chatRepoProvider)
                        .unblockUser(
                          chatId: chatId,
                          myUid: myUid!,
                          otherUid: otherUid,
                        );
                  } else {
                    await ref
                        .read(chatRepoProvider)
                        .blockUser(
                          chatId: chatId,
                          myUid: myUid!,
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

  void _showStartChatWithIdDialog(BuildContext context) {
    final TextEditingController idController = TextEditingController();
    final currentDoc = ref.read(currentUserDocProvider).value?.data();
    final String currentDisplayName =
        (currentDoc?['displayName'] as String?) ?? 'Me';
    final TextEditingController nameController = TextEditingController(
      text: currentDisplayName,
    );

    String? errorText;
    bool isLoading = false;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> handleStartChat() async {
              final String code = idController.text.trim();
              final String customName = nameController.text.trim();

              if (code.isEmpty) {
                setDialogState(() {
                  errorText = 'Please enter a chat ID';
                });
                return;
              }

              if (customName.isEmpty) {
                setDialogState(() {
                  errorText = 'Please enter your name in this chat';
                });
                return;
              }

              setDialogState(() {
                isLoading = true;
                errorText = null;
              });

              try {
                final myUid = ref.read(authRepoProvider).currentUser?.uid;
                if (myUid == null) return;

                final userDoc = await ref
                    .read(userRepoProvider)
                    .findUserByShareCode(code);

                if (userDoc == null || !userDoc.exists) {
                  setDialogState(() {
                    isLoading = false;
                    errorText =
                        'No user found with this ID. Please verify the code.';
                  });
                  return;
                }

                if (userDoc.id == myUid) {
                  setDialogState(() {
                    isLoading = false;
                    errorText = 'You cannot start a chat with your own ID';
                  });
                  return;
                }

                final myDoc = await ref
                    .read(userRepoProvider)
                    .getUserDoc(myUid);
                final myData = myDoc.data() ?? {};

                // Check daily chat quota
                final int remaining = UserRepo.calculateRemainingChats(myData);
                if (remaining <= 0) {
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                    QuotaRewardDialog.show(
                      context,
                      ref,
                      title: 'Chat Limit Reached',
                      description:
                          'You have used all 5 chats for today (resets at midnight).\n\nWatch a short video to get +3 extra chats and start chatting now!',
                      onRewardGranted: () =>
                          _showStartChatWithIdDialog(context),
                    );
                  }
                  return;
                }

                final String? myPhoto = myData['photoUrl'] as String?;

                final otherData = userDoc.data() ?? {};
                final String otherName =
                    (otherData['displayName'] as String?) ?? 'User';
                final String? otherPhoto = otherData['photoUrl'] as String?;

                // Always starts a brand new independent ID chat with custom chosen name
                final chatRef = await ref
                    .read(chatRepoProvider)
                    .createOrGetChat(
                      uidA: myUid,
                      uidB: userDoc.id,
                      nameA: customName,
                      nameB: otherName,
                      photoA: myPhoto,
                      photoB: otherPhoto,
                      creatorId: myUid,
                      source: 'id',
                    );

                // Consume 1 chat quota
                await ref.read(userRepoProvider).consumeChatQuota(myUid);

                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                  context.push('/chat/${chatRef.id}');
                }
              } catch (e) {
                setDialogState(() {
                  isLoading = false;
                  errorText = RequestErrorService.messageFor(e);
                });
              }
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  Icon(
                    Icons.person_add_alt_1_rounded,
                    color: AppPalette.of(context).primary,
                    size: 24,
                  ),
                  SizedBox(width: 10),
                  Text('Start Chat with ID'),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Enter friend\'s unique ID and choose how your name appears:',
                      style: TextStyle(fontSize: 13, color: AppPalette.of(context).subtitle),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: idController,
                      autofocus: true,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: 'Friend\'s Chat ID',
                        hintText: 'e.g. RC-8F2B-9D4A-1E7C',
                        errorText: errorText,
                        prefixIcon: Icon(
                          Icons.tag_rounded,
                          color: AppPalette.of(context).subtitle,
                          size: 20,
                        ),
                        suffixIcon: IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: Icon(
                            Icons.paste_rounded,
                            color: AppPalette.of(context).primary,
                            size: 20,
                          ),
                          tooltip: 'Paste from clipboard',
                          onPressed: () async {
                            final data = await Clipboard.getData(
                              Clipboard.kTextPlain,
                            );
                            if (data?.text != null) {
                              idController.text = data!.text!.trim();
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: 'Your Name in This Chat',
                        hintText: 'Enter custom name/nickname',
                        prefixIcon: Icon(
                          Icons.badge_outlined,
                          color: AppPalette.of(context).subtitle,
                          size: 20,
                        ),
                        helperText:
                            'Your profile picture will be shown normally',
                      ),
                      onSubmitted: (_) => handleStartChat(),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isLoading ? null : handleStartChat,
                  child: isLoading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppPalette.of(context).onPrimary,
                          ),
                        )
                      : const Text('Start Chat'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildOriginBadge(
    BuildContext context, {
    required bool isRandom,
  }) {
    final Color accent = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: accent.withValues(alpha: 0.34)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            isRandom ? Icons.shuffle_rounded : Icons.tag_rounded,
            size: 12,
            color: accent,
          ),
          const SizedBox(width: 4),
          Text(
            isRandom ? 'Random' : 'ID',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatItem({
    required BuildContext context,
    required WidgetRef ref,
    required String chatId,
    required String otherUid,
    required String otherName,
    required String? otherPhoto,
    required String lastMessage,
    required Timestamp? lastTs,
    required int unreadCount,
    required bool hasUnread,
    required bool isOnline,
    required String lastSeenStr,
    required String? myUid,
    required String creatorId,
    required String source,
    required bool isLastSenderByMe,
    required bool isLastMessageSeen,
  }) {
    final currentUserDoc = ref.read(currentUserDocProvider).value;
    final List<dynamic> blockedUids =
        currentUserDoc?.data()?['blockedUids'] ?? [];
    final bool isBlocked = blockedUids.contains(otherUid);

    final bool isRandom = source == 'random';

    return Dismissible(
      key: ValueKey('chat_$chatId'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (direction) async {
        await HapticFeedback.lightImpact();
        return true;
      },
      onDismissed: (direction) async {
        await ref
            .read(chatRepoProvider)
            .deleteChat(chatId: chatId, uid: myUid!);
        if (context.mounted) {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 5),
              content: Text('Chat with $otherName deleted'),
              action: SnackBarAction(
                label: 'Undo',
                textColor: AppPalette.of(context).primary,
                onPressed: () async {
                  await ref
                      .read(chatRepoProvider)
                      .db
                      .collection('chats')
                      .doc(chatId)
                      .update({
                        'deletedBy': FieldValue.arrayRemove([myUid]),
                      });
                },
              ),
            ),
          );
        }
      },
      background: Container(
        color: AppPalette.of(context).error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Icon(
          Icons.delete_outline_rounded,
          color: Colors.white,
          size: 26,
        ),
      ),
      child: Column(
        children: <Widget>[
          InkWell(
            onTap: () => context.push('/chat/$chatId'),
            onLongPress: () => _showChatOptions(
              context: context,
              ref: ref,
              chatId: chatId,
              otherUid: otherUid,
              otherName: otherName,
              isBlocked: isBlocked,
              myUid: myUid,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: <Widget>[
                  // Avatar with presence ring
                  UserAvatar(
                    photoUrl: otherPhoto,
                    displayName: otherName,
                    radius: 26,
                    showOnlineDot: isOnline,
                    heroTag: 'avatar_$otherUid',
                  ),
                  const SizedBox(width: 14),

                  // Name + last message + origin badge
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      otherName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall!
                                          .copyWith(
                                            fontWeight: hasUnread
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  _buildOriginBadge(
                                    context,
                                    isRandom: isRandom,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (isLastSenderByMe) ...[
                              Icon(
                                isLastMessageSeen
                                    ? Icons.check_circle_rounded
                                    : Icons.check_rounded,
                                size: 14,
                                color: isLastMessageSeen
                                    ? AppPalette.of(context).primary
                                    : AppPalette.of(context).subtitle.withValues(alpha: 0.8),
                              ),
                              const SizedBox(width: 4),
                            ],
                            Expanded(
                              child: Text(
                                lastMessage,
                                style: Theme.of(context).textTheme.bodySmall!
                                    .copyWith(
                                      color: hasUnread
                                          ? AppPalette.of(context).onSurface.withValues(
                                              alpha: 0.85,
                                            )
                                          : AppPalette.of(context).subtitle,
                                      fontWeight: hasUnread
                                          ? FontWeight.w500
                                          : FontWeight.w400,
                                    ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Timestamp + unread count badge
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        isOnline ? 'Online' : lastSeenStr,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          fontSize: 11,
                          color: isOnline
                              ? Theme.of(context).colorScheme.primary
                              : AppPalette.of(context).subtitle,
                          fontWeight: isOnline
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            _formatTimestamp(lastTs),
                            style: Theme.of(context).textTheme.bodySmall!
                                .copyWith(
                                  fontSize: 12,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  color: hasUnread
                                      ? Theme.of(context).colorScheme.primary
                                      : AppPalette.of(context).subtitle,
                                  fontWeight: hasUnread
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                          ),
                          if (hasUnread) ...<Widget>[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppPalette.of(context).unreadBadge,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                unreadCount.toString(),
                                style: TextStyle(
                                  color: AppPalette.of(context).onPrimary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Divider(indent: 76),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required IconData icon,
    required ChatFilter filter,
    Color? activeColor,
  }) {
    final bool isSelected = _selectedFilter == filter;
    final Color color = activeColor ?? AppPalette.of(context).primary;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        selected: isSelected,
        showCheckmark: false,
        avatar: Icon(
          icon,
          size: 14,
          color: isSelected
              ? AppPalette.of(context).onPrimary
              : AppPalette.of(context).subtitle,
        ),
        label: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected
                ? AppPalette.of(context).onPrimary
                : AppPalette.of(context).onSurface,
          ),
        ),
        backgroundColor: AppPalette.of(context).surface,
        selectedColor: color,
        side: BorderSide(
          color: isSelected ? color : AppPalette.of(context).outline.withValues(alpha: 0.4),
          width: 1,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        onSelected: (bool selected) {
          setState(() {
            _selectedFilter = selected ? filter : ChatFilter.all;
          });
        },
      ),
    );
  }

  Widget _buildSkeletonFeed() {
    return Shimmer.fromColors(
      baseColor: AppPalette.of(context).shimmerBase,
      highlightColor: AppPalette.of(context).shimmerHighlight,
      child: ListView.builder(
        itemCount: 6,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemBuilder: (_, __) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const CircleAvatar(radius: 26, backgroundColor: Colors.white),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 140,
                      height: 14,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 200,
                      height: 12,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 36,
                height: 12,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatsAsync = ref.watch(userChatsProvider);
    final String? myUid = ref.read(authRepoProvider).currentUser?.uid;

    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Consumer(
            builder: (context, ref, _) {
              final userDocAsync = ref.watch(currentUserDocProvider);
              return userDocAsync.when(
                data: (doc) {
                  final data = doc.data();
                  return Center(
                    child: UserAvatar(
                      photoUrl: data?['photoUrl'] as String?,
                      displayName: data?['displayName'] as String?,
                      radius: 18,
                      onTap: () => context.push('/profile'),
                    ),
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              );
            },
          ),
        ),
        title: const Text('Chats'),
        actions: <Widget>[
          // Remaining chats quota badge & increase button with Tabular figures
          Consumer(
            builder: (context, ref, _) {
              final myDocAsync = ref.watch(currentUserDocProvider);
              final myData = myDocAsync.value?.data();
              final int remaining = UserRepo.calculateRemainingChats(myData);

              return ActionChip(
                label: Text(
                  '$remaining chats',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                backgroundColor: AppPalette.of(context).surface,
                side: BorderSide(
                  color: remaining == 0
                      ? AppPalette.of(context).error
                      : AppPalette.of(context).primary.withValues(alpha: 0.3),
                ),
                onPressed: () {
                  QuotaRewardDialog.show(context, ref);
                },
              );
            },
          ),
          const SizedBox(width: 4),

          // Start chat with ID button
          IconButton(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: Icon(
              Icons.person_add_alt_1_rounded,
              color: AppPalette.of(context).primary,
            ),
            tooltip: 'Start chat with ID',
            onPressed: () => _showStartChatWithIdDialog(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // ── 4 Filter Buttons Bar ──
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _buildFilterChip(
                  label: 'All',
                  icon: Icons.all_inclusive_rounded,
                  filter: ChatFilter.all,
                  activeColor: AppPalette.of(context).primary,
                ),
                _buildFilterChip(
                  label: 'Sent',
                  icon: Icons.north_east_rounded,
                  filter: ChatFilter.sent,
                  activeColor: AppPalette.of(context).primary,
                ),
                _buildFilterChip(
                  label: 'Received',
                  icon: Icons.south_west_rounded,
                  filter: ChatFilter.received,
                  activeColor: AppPalette.of(context).primary,
                ),
                _buildFilterChip(
                  label: 'Random',
                  icon: Icons.shuffle_rounded,
                  filter: ChatFilter.random,
                  activeColor: AppPalette.of(context).primary,
                ),
                _buildFilterChip(
                  label: 'ID',
                  icon: Icons.tag_rounded,
                  filter: ChatFilter.id,
                  activeColor: AppPalette.of(context).primary,
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // ── Chat List ──
          Expanded(
            child: chatsAsync.when(
              data: (snapshot) {
                // Filter out chats deleted by current user
                var docs = snapshot.docs.where((doc) {
                  final List<dynamic> deletedBy = doc.data()['deletedBy'] ?? [];
                  return !deletedBy.contains(myUid);
                }).toList();

                if (docs.isEmpty) {
                  return _EmptyState(
                    onStartWithId: () => _showStartChatWithIdDialog(context),
                  );
                }

                // Apply active 4-way filter
                if (_selectedFilter != ChatFilter.all) {
                  docs = docs.where((doc) {
                    final data = doc.data();
                    final String creatorId =
                        (data['creatorId'] as String?) ?? '';
                    final String source =
                        (data['source'] as String?) ?? 'random';
                    final bool isSentByMe = creatorId == myUid;

                    switch (_selectedFilter) {
                      case ChatFilter.sent:
                        return isSentByMe;
                      case ChatFilter.received:
                        return !isSentByMe;
                      case ChatFilter.random:
                        return source == 'random';
                      case ChatFilter.id:
                        return source == 'id';
                      case ChatFilter.all:
                        return true;
                    }
                  }).toList();
                }

                if (docs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.filter_list_off_rounded,
                            size: 48,
                            color: AppPalette.of(context).subtitle.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No matching chats for this filter',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _selectedFilter = ChatFilter.all;
                              });
                            },
                            child: const Text('Clear Filter'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                // Sort by lastTimestamp descending
                docs.sort((a, b) {
                  final aTs = _parseTimestamp(a.data()['lastTimestamp']);
                  final bTs = _parseTimestamp(b.data()['lastTimestamp']);
                  final aMs = aTs?.millisecondsSinceEpoch ?? 0;
                  final bMs = bTs?.millisecondsSinceEpoch ?? 0;
                  return bMs.compareTo(aMs);
                });

                return ListView.builder(
                  padding: const EdgeInsets.only(top: 4),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data();
                    final List<dynamic> participants =
                        (data['participants'] as List<dynamic>?) ?? [];
                    final Map<String, dynamic> names =
                        (data['participantNames'] as Map<String, dynamic>?) ??
                        {};
                    final Map<String, dynamic> photos =
                        (data['participantPhotos'] as Map<String, dynamic>?) ??
                        {};
                    final String creatorId =
                        (data['creatorId'] as String?) ?? '';
                    final String source =
                        (data['source'] as String?) ?? 'random';

                    // Find the other participant
                    final String otherUid = participants.firstWhere(
                      (uid) => uid != myUid,
                      orElse: () => '',
                    );

                    final String otherName =
                        (names[otherUid] as String?) ?? 'User';
                    final String? otherPhoto = photos[otherUid] as String?;
                    final String lastMessage =
                        (data['lastMessage'] as String?) ?? 'No messages yet';
                    final Timestamp? lastTs =
                        data['lastTimestamp'] as Timestamp?;
                    final int unreadCount =
                        (data['unreadCount_$myUid'] as num?)?.toInt() ?? 0;
                    final bool hasUnread = unreadCount > 0;
                    final List<dynamic> unreadBy =
                        (data['unreadBy'] as List<dynamic>?) ?? [];
                    final int otherUnreadCount =
                        (data['unreadCount_$otherUid'] as num?)?.toInt() ?? 0;
                    final bool isLastSenderByMe =
                        unreadBy.contains(otherUid) ||
                        (!unreadBy.contains(myUid) && unreadCount == 0);
                    final bool isLastMessageSeen =
                        isLastSenderByMe &&
                        !unreadBy.contains(otherUid) &&
                        otherUnreadCount == 0;

                    return Consumer(
                      builder: (context, ref, _) {
                        ref.watch(presenceClockProvider);
                        final otherDocAsync = ref.watch(
                          otherUserDocProvider(otherUid),
                        );
                        final otherData = otherDocAsync.value?.data();
                        final Timestamp? lastActive = _parseTimestamp(
                          otherData?['lastActiveAt'],
                        );
                        final bool isOnline = isUserOnline(lastActive);
                        final String lastSeenStr = _formatLastSeen(lastActive);

                        return _buildChatItem(
                          context: context,
                          ref: ref,
                          chatId: doc.id,
                          otherUid: otherUid,
                          otherName: otherName,
                          otherPhoto: otherPhoto,
                          lastMessage: lastMessage,
                          lastTs: lastTs,
                          unreadCount: unreadCount,
                          hasUnread: hasUnread,
                          isOnline: isOnline,
                          lastSeenStr: lastSeenStr,
                          myUid: myUid,
                          creatorId: creatorId,
                          source: source,
                          isLastSenderByMe: isLastSenderByMe,
                          isLastMessageSeen: isLastMessageSeen,
                        );
                      },
                    );
                  },
                );
              },
              loading: () => _buildSkeletonFeed(),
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
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        RequestErrorService.messageFor(error),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    TextButton(
                      onPressed: () => ref.invalidate(userChatsProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onStartWithId;

  const _EmptyState({required this.onStartWithId});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppPalette.of(context).primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chat_bubble_outline_rounded,
                size: 40,
                color: AppPalette.of(context).primary,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No conversations yet',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Discover random people or start a direct conversation with a friend\'s ID.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton.icon(
                  onPressed: () => context.go('/discover'),
                  icon: const Icon(Icons.explore_rounded, size: 18),
                  label: const Text('Discover'),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: onStartWithId,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: const Text('Start with ID'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
