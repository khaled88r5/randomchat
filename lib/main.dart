import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart' as fa;
import 'package:randomchat/core/config/firebase_options.dart';
import 'package:randomchat/core/router.dart';
import 'package:randomchat/core/theme.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/data/repositories/user_repo.dart';
import 'package:randomchat/core/services/ad_service.dart';
import 'package:randomchat/core/services/notification_service.dart';
import 'package:randomchat/core/theme_settings.dart';

class _UserPreferenceTextScaler extends TextScaler {
  const _UserPreferenceTextScaler(this.platformScaler, this.preferenceScale);

  final TextScaler platformScaler;
  final double preferenceScale;

  @override
  double scale(double fontSize) =>
      platformScaler.scale(fontSize) * preferenceScale;

  @override
  double get textScaleFactor => scale(1);

  @override
  TextScaler clamp({
    double minScaleFactor = 0,
    double maxScaleFactor = double.infinity,
  }) {
    return _UserPreferenceTextScaler(
      platformScaler.clamp(
        minScaleFactor: minScaleFactor / preferenceScale,
        maxScaleFactor: maxScaleFactor / preferenceScale,
      ),
      preferenceScale,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _UserPreferenceTextScaler &&
      other.platformScaler == platformScaler &&
      other.preferenceScale == preferenceScale;

  @override
  int get hashCode => Object.hash(platformScaler, preferenceScale);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await AdService().initialize();
  runApp(const ProviderScope(child: RandomChatApp()));
}

class RandomChatApp extends ConsumerStatefulWidget {
  const RandomChatApp({super.key});

  @override
  ConsumerState<RandomChatApp> createState() => _RandomChatAppState();
}

class _RandomChatAppState extends ConsumerState<RandomChatApp>
    with WidgetsBindingObserver {
  Timer? _heartbeatTimer;
  Timer? _offlineTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startHeartbeat();

    // Start listening for notifications if user is already logged in
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = ref.read(authRepoProvider).currentUser;
      if (user != null) {
        NotificationService().startListening(user.uid);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _heartbeatTimer?.cancel();
    _offlineTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _offlineTimer?.cancel();
      _startHeartbeat();
    } else {
      _heartbeatTimer?.cancel();
      _offlineTimer?.cancel();
      // Grace period of 45 seconds before writing offline status
      _offlineTimer = Timer(const Duration(seconds: 45), () {
        _goOffline();
      });
    }
  }

  void _goOffline() {
    final String? uid = ref.read(authRepoProvider).currentUser?.uid;
    if (uid != null) {
      ref.read(userRepoProvider).updateOfflineStatus(uid);
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _updateOnlineStatus(),
    );
    // Also update immediately
    _updateOnlineStatus();
  }

  void _updateOnlineStatus() {
    final String? uid = ref.read(authRepoProvider).currentUser?.uid;
    if (uid != null) {
      ref.read(userRepoProvider).updateOnlineStatus(uid);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Listen for auth changes to register/unregister the notification listener
    ref.listen<AsyncValue<fa.User?>>(authStateProvider, (previous, next) {
      final user = next.value;
      if (user != null) {
        NotificationService().startListening(user.uid);
      } else {
        NotificationService().stopListening();
      }
    });

    final themeSettings = ref.watch(themeSettingsProvider);

    return MaterialApp.router(
      title: 'RandomChat',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(
        themeSettings.preset,
        accentOverride: themeSettings.accentColor,
      ),
      darkTheme: buildAppTheme(
        themeSettings.preset,
        accentOverride: themeSettings.accentColor,
        isDarkMode: true,
      ),
      themeMode: themeSettings.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      builder: (context, child) {
        final MediaQueryData mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: _UserPreferenceTextScaler(
              mediaQuery.textScaler,
              themeSettings.textScale,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      routerConfig: appRouter,
    );
  }
}
