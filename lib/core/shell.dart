import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:randomchat/core/providers.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/shared/presentation/widgets/ad_banner_widget.dart';
import 'package:randomchat/data/repositories/user_repo.dart';

class AppShell extends ConsumerStatefulWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final String? myUid = ref.read(authRepoProvider).currentUser?.uid;
      if (myUid != null) {
        ref.read(userRepoProvider).checkAndUpdateStreak(myUid);
      }
    });
  }

  int _indexFromLocation(String location) {
    if (location.startsWith('/discover')) return 1;
    return 0; // /chats
  }

  @override
  Widget build(BuildContext context) {
    final String loc = GoRouterState.of(context).uri.toString();
    final int currentIndex = _indexFromLocation(loc);

    final String? myUid = ref.read(authRepoProvider).currentUser?.uid;
    int unreadChatsCount = 0;
    if (myUid != null) {
      final chatsAsync = ref.watch(userChatsProvider);
      chatsAsync.whenData((snapshot) {
        final docs = snapshot.docs.where((doc) {
          final List<dynamic> deletedBy = doc.data()['deletedBy'] ?? [];
          if (deletedBy.contains(myUid)) return false;

          final data = doc.data();
          final int count = (data['unreadCount_$myUid'] as num?)?.toInt() ?? 0;
          return count > 0;
        });
        unreadChatsCount = docs.length;
      });
    }

    return PopScope(
      canPop: currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          context.go('/chats');
        }
      },
      child: Scaffold(
        body: widget.child,
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Banner Ad directly above the bottom navigation bar
            const AdBannerWidget(margin: EdgeInsets.only(top: 2, bottom: 2)),
            NavigationBar(
              selectedIndex: currentIndex,
              height: 64,
              destinations: <NavigationDestination>[
                NavigationDestination(
                  icon: unreadChatsCount > 0
                      ? Badge(
                          label: Text(unreadChatsCount.toString()),
                          child: const Icon(Icons.chat_bubble_outline_rounded),
                        )
                      : const Icon(Icons.chat_bubble_outline_rounded),
                  selectedIcon: unreadChatsCount > 0
                      ? Badge(
                          label: Text(unreadChatsCount.toString()),
                          child: const Icon(Icons.chat_bubble_rounded),
                        )
                      : const Icon(Icons.chat_bubble_rounded),
                  label: 'Chats',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.explore_outlined),
                  selectedIcon: Icon(Icons.explore_rounded),
                  label: 'Discover',
                ),
              ],
              onDestinationSelected: (int idx) {
                switch (idx) {
                  case 0:
                    context.go('/chats');
                    break;
                  case 1:
                    context.go('/discover');
                    break;
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
