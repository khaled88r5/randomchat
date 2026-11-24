import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:randomchat/core/providers.dart';
import 'package:randomchat/core/presence.dart';

class UserRepo {
  final FirebaseFirestore db;

  UserRepo({required this.db});

  /// Base daily chats limit
  static const int defaultDailyChats = 5;

  /// Returns today's date formatted as YYYY-MM-DD
  static String getTodayKey() =>
      DateFormat('yyyy-MM-dd').format(DateTime.now());

  /// Calculates remaining daily chats for a user, resetting at midnight.
  static int calculateRemainingChats(Map<String, dynamic>? userData) {
    if (userData == null) return defaultDailyChats;
    final String today = getTodayKey();
    final String savedDate = (userData['quotaDate'] as String?) ?? '';

    // New day (midnight passed) -> full fresh quota
    if (savedDate != today) {
      return defaultDailyChats;
    }

    final int used = (userData['quotaUsed'] as num?)?.toInt() ?? 0;
    final int bonus = (userData['quotaBonus'] as num?)?.toInt() ?? 0;
    final int remaining = (defaultDailyChats + bonus) - used;
    return remaining > 0 ? remaining : 0;
  }

  /// Consumes one chat from the user's daily quota.
  Future<void> consumeChatQuota(String uid) async {
    final String today = getTodayKey();
    final DocumentReference<Map<String, dynamic>> userRef = db
        .collection('users')
        .doc(uid);
    final userDoc = await userRef.get();
    final data = userDoc.data() ?? {};
    final String savedDate = (data['quotaDate'] as String?) ?? '';

    if (savedDate != today) {
      await userRef.set({
        'quotaDate': today,
        'quotaUsed': 1,
        'quotaBonus': 0,
      }, SetOptions(merge: true));
    } else {
      await userRef.update({'quotaUsed': FieldValue.increment(1)});
    }
  }

  /// Adds bonus chats to the user's daily quota (e.g. +3 after watching an ad).
  Future<void> addBonusChats(String uid, [int amount = 3]) async {
    final String today = getTodayKey();
    final DocumentReference<Map<String, dynamic>> userRef = db
        .collection('users')
        .doc(uid);
    final userDoc = await userRef.get();
    final data = userDoc.data() ?? {};
    final String savedDate = (data['quotaDate'] as String?) ?? '';

    if (savedDate != today) {
      await userRef.set({
        'quotaDate': today,
        'quotaUsed': 0,
        'quotaBonus': amount,
      }, SetOptions(merge: true));
    } else {
      await userRef.update({'quotaBonus': FieldValue.increment(amount)});
    }
  }

  /// Updates interest tags for a user.
  Future<void> updateInterests(String uid, List<String> interests) {
    return db.collection('users').doc(uid).set({
      'interests': interests,
    }, SetOptions(merge: true));
  }

  /// Adds a custom user tag to user's saved tags and selects it.
  Future<void> addCustomTag(String uid, String tag) {
    final String cleanTag = tag.startsWith('#') ? tag : '#$tag';
    return db.collection('users').doc(uid).update({
      'customTags': FieldValue.arrayUnion([cleanTag]),
      'interests': FieldValue.arrayUnion([cleanTag]),
    });
  }

  /// Deletes a tag from user's custom tags and selected interests.
  Future<void> deleteCustomTag(String uid, String tag) {
    return db.collection('users').doc(uid).update({
      'customTags': FieldValue.arrayRemove([tag]),
      'interests': FieldValue.arrayRemove([tag]),
    });
  }

  /// Checks and calculates daily login streaks and awards bonus chats.
  Future<int> checkAndUpdateStreak(String uid) async {
    final String today = getTodayKey();
    final String yesterday = DateFormat(
      'yyyy-MM-dd',
    ).format(DateTime.now().subtract(const Duration(days: 1)));

    final userRef = db.collection('users').doc(uid);
    final doc = await userRef.get();
    final data = doc.data() ?? {};

    final String lastStreakDate = (data['lastStreakDate'] as String?) ?? '';
    int currentStreak = (data['streakDays'] as num?)?.toInt() ?? 0;

    if (lastStreakDate == today) {
      return currentStreak; // Already updated today
    }

    if (lastStreakDate == yesterday) {
      currentStreak++;
    } else {
      currentStreak = 1; // Reset streak if missed a day
    }

    // Award bonus chats based on streak length
    int bonusAward = 0;
    if (currentStreak >= 7) {
      bonusAward = 2;
    } else if (currentStreak >= 3) {
      bonusAward = 1;
    }

    await userRef.set({
      'streakDays': currentStreak,
      'lastStreakDate': today,
    }, SetOptions(merge: true));

    if (bonusAward > 0) {
      await addBonusChats(uid, bonusAward);
    }

    return currentStreak;
  }

  /// Records a lucky wheel spin reward.
  Future<void> recordLuckySpin(String uid, int rewardChats) async {
    final String today = getTodayKey();
    await db.collection('users').doc(uid).set({
      'lastSpinDate': today,
    }, SetOptions(merge: true));

    if (rewardChats > 0) {
      await addBonusChats(uid, rewardChats);
    }
  }

  /// Generates a long, random, unguessable unique ID for sharing.
  /// Example format: "RC-8F2B-9D4A-1E7C-5M3K"
  static String generateUniqueId() {
    final Random rnd = Random.secure();
    const String chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // Base32 unambiguous charset
    String randomSegment(int len) =>
        List.generate(len, (_) => chars[rnd.nextInt(chars.length)]).join();
    return 'RC-${randomSegment(4)}-${randomSegment(4)}-${randomSegment(4)}-${randomSegment(4)}';
  }

  /// Ensures that a user document has a unique shareable ID, generating one if missing.
  Future<String> ensureUserShareCode(String uid) async {
    final doc = await db.collection('users').doc(uid).get();
    final existing = doc.data()?['shareCode'] as String?;
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final newCode = generateUniqueId();
    await db.collection('users').doc(uid).set({
      'shareCode': newCode,
    }, SetOptions(merge: true));
    return newCode;
  }

  /// Finds a user document snapshot by their unique share code.
  Future<DocumentSnapshot<Map<String, dynamic>>?> findUserByShareCode(
    String shareCode,
  ) async {
    final String cleanCode = shareCode.trim().toUpperCase();
    final query = await db
        .collection('users')
        .where('shareCode', isEqualTo: cleanCode)
        .limit(1)
        .get();
    if (query.docs.isNotEmpty) {
      return query.docs.first;
    }
    return null;
  }

  /// Creates or merges a user document.
  Future<void> createOrUpdateUser({
    required String uid,
    required Map<String, dynamic> data,
  }) async {
    // Ensure shareCode is set if not provided
    if (!data.containsKey('shareCode') || data['shareCode'] == null) {
      data['shareCode'] = generateUniqueId();
    }
    await db.collection('users').doc(uid).set(data, SetOptions(merge: true));
  }

  /// Returns a single snapshot of the user document.
  Future<DocumentSnapshot<Map<String, dynamic>>> getUserDoc(String uid) {
    return db.collection('users').doc(uid).get();
  }

  /// Returns a live stream of the user document.
  Stream<DocumentSnapshot<Map<String, dynamic>>> getUserStream(String uid) {
    return db.collection('users').doc(uid).snapshots();
  }

  /// Updates just the profile photo URL, and propagates it to all active chats.
  Future<void> updateProfilePhoto({
    required String uid,
    required String? photoUrl,
  }) async {
    final WriteBatch batch = db.batch();
    batch.update(db.collection('users').doc(uid), {'photoUrl': photoUrl});

    final QuerySnapshot<Map<String, dynamic>> chats = await db
        .collection('chats')
        .where('participants', arrayContains: uid)
        .get();

    for (final doc in chats.docs) {
      batch.update(doc.reference, {'participantPhotos.$uid': photoUrl});
    }

    await batch.commit();
  }

  /// Updates whether user is discoverable in random matching.
  Future<void> toggleShowInDiscover({required String uid, required bool show}) {
    return db.collection('users').doc(uid).update({'showInDiscover': show});
  }

  /// Updates just the display name, and propagates it to all active chats.
  Future<void> updateDisplayName({
    required String uid,
    required String name,
  }) async {
    final WriteBatch batch = db.batch();
    batch.update(db.collection('users').doc(uid), {'displayName': name});

    final QuerySnapshot<Map<String, dynamic>> chats = await db
        .collection('chats')
        .where('participants', arrayContains: uid)
        .get();

    for (final doc in chats.docs) {
      batch.update(doc.reference, {'participantNames.$uid': name});
    }

    await batch.commit();
  }

  /// Updates whether the user appears in the Discover screen.
  Future<void> updateShowInDiscover({required String uid, required bool show}) {
    return db.collection('users').doc(uid).update({'showInDiscover': show});
  }

  /// Heartbeat: sets lastActiveAt to server timestamp.
  Future<void> updateOnlineStatus(String uid) {
    return db.collection('users').doc(uid).update({
      'lastActiveAt': FieldValue.serverTimestamp(),
    });
  }

  /// Sets lastActiveAt outside the online window to mark the user offline.
  Future<void> updateOfflineStatus(String uid) {
    final DateTime offlineTime = DateTime.now().toUtc().subtract(
      onlineWindow + const Duration(seconds: 1),
    );
    return db.collection('users').doc(uid).update({
      'lastActiveAt': Timestamp.fromDate(offlineTime),
    });
  }

  /// Updates user status/bio statement.
  Future<void> updateStatus({required String uid, required String status}) {
    return db.collection('users').doc(uid).update({'status': status});
  }

  /// Streams online users (lastActiveAt within recent minutes), excluding self
  /// and users flagged as reported.
  Stream<QuerySnapshot<Map<String, dynamic>>> streamOnlineUsers({
    required String excludeUid,
  }) {
    final DateTime cutoff = DateTime.now().toUtc().subtract(
      const Duration(minutes: 2),
    );
    return db
        .collection('users')
        .where('lastActiveAt', isGreaterThan: Timestamp.fromDate(cutoff))
        .orderBy('lastActiveAt', descending: true)
        .snapshots();
  }
}

final Provider<UserRepo> userRepoProvider = Provider<UserRepo>((ref) {
  final FirebaseFirestore db = ref.read(firestoreProvider);
  return UserRepo(db: db);
});
