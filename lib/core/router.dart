import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart' as fa;
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/features/auth/presentation/screens/login_screen.dart';
import 'package:randomchat/features/auth/presentation/screens/signup_screen.dart';
import 'package:randomchat/features/auth/presentation/screens/verification_screen.dart';
import 'package:randomchat/features/chat/presentation/screens/chat_list_screen.dart';
import 'package:randomchat/features/discover/presentation/screens/chooser_screen.dart';
import 'package:randomchat/features/chat/presentation/screens/chat_screen.dart';
import 'package:randomchat/features/profile/presentation/screens/profile_screen.dart';
import 'package:randomchat/core/shell.dart';

class GoRouterRefreshStream extends ChangeNotifier {
  late final StreamSubscription<dynamic> _subscription;

  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

final GoRouter appRouter = GoRouter(
  initialLocation: '/login',
  refreshListenable: GoRouterRefreshStream(
    fa.FirebaseAuth.instance.authStateChanges(),
  ),
  routes: <RouteBase>[
    // ── Auth routes (no shell) ──
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
    GoRoute(path: '/signup', builder: (context, state) => const SignupScreen()),
    GoRoute(
      path: '/verify',
      builder: (context, state) => const VerificationScreen(),
    ),

    // ── Main app (shell with bottom nav) ──
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: <GoRoute>[
        GoRoute(
          path: '/chats',
          builder: (context, state) => const ChatListScreen(),
        ),
        GoRoute(
          path: '/discover',
          builder: (context, state) => const ChooserScreen(),
        ),
      ],
    ),

    // ── Standalone routes (no bottom nav) ──
    GoRoute(
      path: '/profile',
      builder: (context, state) => const ProfileScreen(),
    ),
    GoRoute(
      path: '/chat/:chatId',
      builder: (context, state) =>
          ChatScreen(chatId: state.pathParameters['chatId']!),
    ),
  ],
  redirect: (context, state) {
    final container = ProviderScope.containerOf(context, listen: false);
    final AuthRepo auth = container.read(authRepoProvider);
    final bool authed = auth.currentUser != null;
    final bool verified = auth.isEmailVerified;
    final String location = state.matchedLocation;

    // Auth routes
    const List<String> authRoutes = ['/login', '/signup'];
    final bool onAuthRoute = authRoutes.contains(location);
    final bool onVerifyRoute = location == '/verify';

    // Not logged in → go to login
    if (!authed && !onAuthRoute) return '/login';

    // Logged in but not verified → go to verify
    if (authed && !verified && !onVerifyRoute && !onAuthRoute) return '/verify';

    // Logged in + verified but on auth/verify page → go to chats
    if (authed && verified && (onAuthRoute || onVerifyRoute)) return '/chats';

    return null;
  },
);
