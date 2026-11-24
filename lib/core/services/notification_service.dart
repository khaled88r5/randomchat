import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:randomchat/core/router.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  String? currentActiveChatId;
  StreamSubscription? _chatsSubscription;
  final Map<String, Timestamp> _lastNotifiedTimestamps = {};

  Future<void> init() async {
    if (_initialized) return;

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings darwinSettings =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        final String? chatId = response.payload;
        if (chatId != null && chatId.isNotEmpty) {
          appRouter.push('/chat/$chatId');
        }
      },
    );

    // Request permissions for Android
    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation != null) {
      await androidImplementation.requestNotificationsPermission();
      await androidImplementation.createNotificationChannel(
        const AndroidNotificationChannel(
          'chat_messages',
          'Chat Messages',
          description: 'Notifications for new chat messages',
          importance: Importance.max,
        ),
      );
    }

    _initialized = true;
  }

  Future<void> showNotification(String title, String body, {String? payload}) async {
    await init();

    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'chat_messages',
      'Chat Messages',
      channelDescription: 'Notifications for new chat messages',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
      playSound: true,
      enableVibration: true,
    );

    const NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    final int id = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    await _localNotifications.show(
      id: id,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: platformDetails,
    );
  }

  void startListening(String myUid) {
    stopListening();

    final FirebaseFirestore db = FirebaseFirestore.instance;
    final DateTime startSessionTime = DateTime.now();

    _chatsSubscription = db
        .collection('chats')
        .where('participants', arrayContains: myUid)
        .snapshots()
        .listen((QuerySnapshot<Map<String, dynamic>> snapshot) {
      for (final DocumentSnapshot<Map<String, dynamic>> doc in snapshot.docs) {
        final Map<String, dynamic> chatData = doc.data() ?? {};
        final String chatId = doc.id;

        // Skip notifying ONLY IF the app is resumed AND active on this exact chat
        final bool isAppResumed = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
        if (chatId == currentActiveChatId && isAppResumed) continue;

        final Timestamp? lastTs = chatData['lastTimestamp'] as Timestamp?;
        final List<dynamic> unreadBy = (chatData['unreadBy'] as List<dynamic>?) ?? [];
        final String? lastMessage = chatData['lastMessage'] as String?;

        if (lastTs == null || lastMessage == null || lastMessage.isEmpty) continue;

        // Check if we already notified about this timestamp
        final Timestamp? lastNotified = _lastNotifiedTimestamps[chatId];
        if (lastNotified != null && lastTs.compareTo(lastNotified) <= 0) continue;

        // Ensure the message is actually new (after app start)
        if (lastTs.toDate().isBefore(startSessionTime.subtract(const Duration(seconds: 5)))) {
          _lastNotifiedTimestamps[chatId] = lastTs;
          continue;
        }

        // Check if the current user has not read it
        if (unreadBy.contains(myUid)) {
          _lastNotifiedTimestamps[chatId] = lastTs;

          final List<dynamic> participants = (chatData['participants'] as List<dynamic>?) ?? [];
          final Map<String, dynamic> names =
              (chatData['participantNames'] as Map<String, dynamic>?) ?? {};
          final String otherUid = participants.firstWhere(
            (uid) => uid != myUid,
            orElse: () => '',
          ) as String;
          final String otherName = (names[otherUid] as String?) ?? 'RandomChat';

          showNotification(otherName, lastMessage, payload: chatId);
        }
      }
    });
  }

  void stopListening() {
    _chatsSubscription?.cancel();
    _chatsSubscription = null;
    _lastNotifiedTimestamps.clear();
  }
}
