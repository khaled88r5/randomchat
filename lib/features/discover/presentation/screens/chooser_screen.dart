import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:randomchat/core/providers.dart';
import 'package:randomchat/core/presence.dart';
import 'package:randomchat/core/services/request_error_service.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/data/repositories/chat_repo.dart';
import 'package:randomchat/data/repositories/matching_repo.dart';
import 'package:randomchat/data/repositories/user_repo.dart';
import 'package:randomchat/core/theme.dart';
import 'package:randomchat/shared/presentation/widgets/user_avatar.dart';
import 'package:randomchat/shared/presentation/widgets/report_dialog.dart';
import 'package:randomchat/shared/presentation/widgets/quota_reward_dialog.dart';

class ChooserScreen extends ConsumerStatefulWidget {
  const ChooserScreen({super.key});

  @override
  ConsumerState<ChooserScreen> createState() => _ChooserScreenState();
}

class _ChooserScreenState extends ConsumerState<ChooserScreen>
    with SingleTickerProviderStateMixin {
  QueryDocumentSnapshot<Map<String, dynamic>>? _currentCandidate;
  bool _loading = true;
  bool _chatLoading = false;
  Object? _loadError;
  final Set<String> _seenUids = {};
  String _selectedTag = 'All';
  late final AnimationController _cardCtrl;
  late final Animation<Offset> _slideAnim;
  late final Animation<double> _fadeAnim;

  static const List<String> _topics = [
    'All',
    '#Gaming',
    '#Anime',
    '#Music',
    '#Tech',
    '#Travel',
    '#Fitness',
    '#Movies',
    '#Food',
    '#Art',
    '#Crypto',
  ];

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
    _cardCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _slideAnim = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(1.5, 0),
    ).animate(CurvedAnimation(parent: _cardCtrl, curve: Curves.easeInBack));
    _fadeAnim = Tween<double>(begin: 1.0, end: 0.0).animate(_cardCtrl);

    // Try to load preloaded candidate immediately
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final preloaded = ref.read(preloadProvider);
      if (preloaded != null) {
        setState(() {
          _currentCandidate = preloaded;
          _loading = false;
        });
        ref.read(preloadProvider.notifier).consume();
        _seenUids.add(preloaded.id);
        ref.read(preloadProvider.notifier).preloadNext(_seenUids);
      } else {
        _loadNext();
      }
    });
  }

  @override
  void dispose() {
    _cardCtrl.dispose();
    super.dispose();
  }

  void _onTagSelected(String tag) {
    if (_selectedTag == tag) return;
    setState(() {
      _selectedTag = tag;
      _seenUids.clear();
      _currentCandidate = null;
    });
    _loadNext();
  }

  Future<void> _loadNext() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final String? uid = ref.read(authRepoProvider).currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final String? tagFilter = _selectedTag == 'All' ? null : _selectedTag;

      var candidate = await ref
          .read(matchingRepoProvider)
          .getRandomCandidate(
            currentUid: uid,
            excludeUids: _seenUids,
            tagFilter: tagFilter,
          );

      if (candidate == null && _seenUids.isNotEmpty) {
        _seenUids.clear();
        candidate = await ref
            .read(matchingRepoProvider)
            .getRandomCandidate(
              currentUid: uid,
              excludeUids: _seenUids,
              tagFilter: tagFilter,
            );
      }

      if (candidate != null) {
        _seenUids.add(candidate.id);
      }

      if (!mounted) return;
      setState(() {
        _currentCandidate = candidate;
        _loading = false;
      });

      ref.read(preloadProvider.notifier).preloadNext(_seenUids, tagFilter);

      _cardCtrl.reset();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    }
  }

  Future<void> _skip() async {
    if (_currentCandidate != null) {
      _seenUids.add(_currentCandidate!.id);
    }
    // Animate card out
    await _cardCtrl.forward();
    if (!mounted) return;

    final preloaded = ref.read(preloadProvider);
    if (preloaded != null) {
      setState(() {
        _currentCandidate = preloaded;
      });
      ref.read(preloadProvider.notifier).consume();
      _seenUids.add(preloaded.id);
      ref.read(preloadProvider.notifier).preloadNext(_seenUids);
      _cardCtrl.reset();
    } else {
      await _loadNext();
    }
  }

  Future<void> _startChat() async {
    if (_currentCandidate == null || _chatLoading) return;
    setState(() => _chatLoading = true);
    try {
      final String? myUid = ref.read(authRepoProvider).currentUser?.uid;
      if (myUid == null) return;

      final myDoc = await ref.read(userRepoProvider).getUserDoc(myUid);
      final myData = myDoc.data() ?? {};
      final int remainingChats = UserRepo.calculateRemainingChats(myData);
      if (remainingChats <= 0) {
        if (mounted) {
          QuotaRewardDialog.show(
            context,
            ref,
            title: 'Chat Limit Reached',
            description:
                'You have used all 5 chats for today (resets at midnight).\n\nWatch a short video to get +3 extra chats and start chatting now!',
            onRewardGranted: () => _startChat(),
          );
        }
        return;
      }

      final String myName = (myData['displayName'] as String?) ?? 'Me';
      final String? myPhoto = myData['photoUrl'] as String?;

      final candidateData = _currentCandidate!.data();
      final String otherUid = _currentCandidate!.id;
      final String otherName =
          (candidateData['displayName'] as String?) ?? 'User';
      final String? otherPhoto = candidateData['photoUrl'] as String?;

      final chatRef = await ref
          .read(chatRepoProvider)
          .createOrGetChat(
            uidA: myUid,
            uidB: otherUid,
            nameA: myName,
            nameB: otherName,
            photoA: myPhoto,
            photoB: otherPhoto,
            creatorId: myUid,
            source: 'random',
          );

      await ref.read(userRepoProvider).consumeChatQuota(myUid);

      _seenUids.add(otherUid);

      final preloaded = ref.read(preloadProvider);
      if (preloaded != null) {
        _currentCandidate = preloaded;
        ref.read(preloadProvider.notifier).consume();
        _seenUids.add(preloaded.id);
        ref.read(preloadProvider.notifier).preloadNext(_seenUids);
      } else {
        _loadNext();
      }

      if (mounted) context.push('/chat/${chatRef.id}');
    } on Object catch (error) {
      if (mounted) RequestErrorService.show(context, error);
    } finally {
      if (mounted) setState(() => _chatLoading = false);
    }
  }

  void _report() {
    if (_currentCandidate == null) return;
    final String? myUid = ref.read(authRepoProvider).currentUser?.uid;
    if (myUid == null) return;

    final data = _currentCandidate!.data();
    ReportDialog.show(
      context,
      reporterUid: myUid,
      reportedUid: _currentCandidate!.id,
      reportedName: (data['displayName'] as String?) ?? 'User',
    );
  }

  Widget _buildCandidateSkeleton() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: AppPalette.of(context).surface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 52,
                    backgroundColor: AppPalette.of(context).surfaceVariant,
                  ),
                  const SizedBox(height: 20),
                  Container(
                    width: 140,
                    height: 18,
                    decoration: BoxDecoration(
                      color: AppPalette.of(context).surfaceVariant,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: 220,
                    height: 12,
                    decoration: BoxDecoration(
                      color: AppPalette.of(context).surfaceVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 140,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).surfaceVariant,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 140,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).surfaceVariant,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(presenceClockProvider);
    if (_currentCandidate != null) {
      final otherUid = _currentCandidate!.id;
      ref.listen<AsyncValue<DocumentSnapshot<Map<String, dynamic>>>>(
        otherUserDocProvider(otherUid),
        (previous, next) {
          final doc = next.value;
          if (doc != null && doc.exists) {
            final data = doc.data();
            if (data != null) {
              final Timestamp? lastActive = _parseTimestamp(
                data['lastActiveAt'],
              );
              final bool isOnline = isUserOnline(lastActive);
              final bool show = data['showInDiscover'] as bool? ?? true;
              if (!isOnline || !show) {
                _skip();
              }
            }
          }
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Discover'),
        actions: [
          Consumer(
            builder: (context, ref, _) {
              final myDocAsync = ref.watch(currentUserDocProvider);
              final myData = myDocAsync.value?.data();
              final int remaining = UserRepo.calculateRemainingChats(myData);

              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ActionChip(
                  label: Text(
                    '$remaining chats',
                    style: const TextStyle(
                      fontSize: 12,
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
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Topic / Interest Filter Bar ──
          SizedBox(
            height: 48,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              itemCount: _topics.length,
              itemBuilder: (context, index) {
                final topic = _topics[index];
                final bool isSelected = _selectedTag == topic;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    selected: isSelected,
                    showCheckmark: false,
                    avatar: isSelected
                        ? Icon(
                            Icons.check,
                            size: 14,
                            color: Theme.of(context).colorScheme.onPrimary,
                          )
                        : null,
                    label: Text(
                      topic == 'All' ? 'All' : topic.substring(1),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected
                            ? Theme.of(context).colorScheme.onPrimary
                            : AppPalette.of(context).onSurface,
                      ),
                    ),
                    backgroundColor: AppPalette.of(context).surface,
                    selectedColor: AppPalette.of(context).primary,
                    side: BorderSide(
                      color: isSelected
                          ? AppPalette.of(context).primary
                          : AppPalette.of(context).outline.withValues(alpha: 0.4),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    onSelected: (_) => _onTagSelected(topic),
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: Center(
              child: _loading
                  ? _buildCandidateSkeleton()
                  : _loadError != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_off_outlined,
                          color: AppPalette.of(context).error,
                          size: 36,
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            RequestErrorService.messageFor(_loadError!),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        TextButton(
                          onPressed: _loadNext,
                          child: const Text('Retry'),
                        ),
                      ],
                    )
                  : _currentCandidate == null
                  ? _NoMoreUsers(
                      selectedTag: _selectedTag,
                      onRetry: () {
                        _seenUids.clear();
                        _loadNext();
                      },
                    )
                  : _buildCandidateCard(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCandidateCard(BuildContext context) {
    final data = _currentCandidate!.data();
    final String name = (data['displayName'] as String?) ?? 'User';
    final String? photo = data['photoUrl'] as String?;
    final String? status = (data['status'] as String?)?.trim();
    final Timestamp? lastActive = _parseTimestamp(data['lastActiveAt']);
    final bool isOnline = isUserOnline(lastActive);
    final List<dynamic> candidateInterests =
        (data['interests'] as List<dynamic>?) ?? [];

    return SlideTransition(
      position: _slideAnim,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // ── Profile Card ──
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: AppPalette.of(context).surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppPalette.of(context).outline, width: 0.8),
                ),
                child: Stack(
                  children: [
                    // Report button
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: Icon(
                          Icons.flag_outlined,
                          color: AppPalette.of(context).subtitle,
                          size: 22,
                        ),
                        tooltip: 'Report user',
                        onPressed: _report,
                      ),
                    ),
                    Center(
                      child: Column(
                        children: <Widget>[
                          // Avatar
                          UserAvatar(
                            photoUrl: photo,
                            displayName: name,
                            radius: 56,
                            showOnlineDot: isOnline,
                            heroTag: 'chooser_avatar',
                          ),
                          const SizedBox(height: 20),
                          // Name
                          Text(
                            name,
                            style: Theme.of(context).textTheme.headlineMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          // Bio/Status string
                          if (status != null &&
                              status.isNotEmpty &&
                              status != 'new account') ...[
                            const SizedBox(height: 4),
                            Text(
                              status,
                              style: Theme.of(context).textTheme.bodyMedium!
                                  .copyWith(color: AppPalette.of(context).subtitle),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          if (candidateInterests.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 6,
                              runSpacing: 6,
                              children: candidateInterests.map((t) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppPalette.of(context).primary.withValues(
                                      alpha: 0.12,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppPalette.of(context).primary.withValues(
                                        alpha: 0.3,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    t.toString().replaceFirst('#', ''),
                                    style: TextStyle(
                                      color: AppPalette.of(context).primary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // ── Action buttons (Fixed dimensions to prevent layout shifts) ──
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  // Skip
                  SizedBox(
                    width: 140,
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: _skip,
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('Next'),
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Chat
                  SizedBox(
                    width: 140,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _chatLoading ? null : _startChat,
                      icon: _chatLoading
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppPalette.of(context).onPrimary,
                              ),
                            )
                          : const Icon(Icons.chat_rounded),
                      label: const Text('Chat'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoMoreUsers extends StatelessWidget {
  final VoidCallback onRetry;
  final String selectedTag;
  const _NoMoreUsers({required this.onRetry, this.selectedTag = 'All'});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.people_outline_rounded,
            size: 36,
            color: AppPalette.of(context).subtitle,
          ),
          const SizedBox(height: 16),
          Text(
            selectedTag == 'All'
                ? 'No one else online'
                    : 'No one online for ${selectedTag.replaceFirst('#', '')}',
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            selectedTag == 'All'
                ? 'Try again later.'
                : 'Try another interest.',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}
