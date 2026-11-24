import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:randomchat/core/providers.dart';

class MatchingRepo {
  final FirebaseFirestore db;

  MatchingRepo({required this.db});

  /// Helper to fetch current active chat partner UIDs and compile them into the exclusion set.
  /// If a chat was deleted by the user, that partner is NOT excluded, allowing them to match again.
  Future<Set<String>> _getExcludes(String currentUid, Set<String> excludeUids) async {
    final Set<String> allExcludes = {currentUid, ...excludeUids};
    try {
      final QuerySnapshot<Map<String, dynamic>> chats = await db
          .collection('chats')
          .where('participants', arrayContains: currentUid)
          .get();
      for (final doc in chats.docs) {
        final data = doc.data();
        final List<dynamic> deletedBy = data['deletedBy'] ?? [];
        // If the chat has been deleted by current user, don't exclude the partner
        if (deletedBy.contains(currentUid)) {
          continue;
        }

        final List<dynamic> participants = data['participants'] ?? [];
        for (final p in participants) {
          if (p != currentUid) {
            allExcludes.add(p as String);
          }
        }
      }
    } catch (_) {}
    return allExcludes;
  }

  /// Returns a single random online candidate user, excluding the current user,
  /// previously seen UIDs, active chat partners, and users flagged as reported/hidden or blocked.
  /// Optional [tagFilter] restricts candidates to those who selected a specific interest topic.
  Future<QueryDocumentSnapshot<Map<String, dynamic>>?> getRandomCandidate({
    required String currentUid,
    required Set<String> excludeUids,
    String? tagFilter,
  }) async {
    final Set<String> allExcludes = await _getExcludes(currentUid, excludeUids);
    
    // Fetch blocker list for the current user
    final DocumentSnapshot<Map<String, dynamic>> myDoc =
        await db.collection('users').doc(currentUid).get();
    final List<dynamic> blockedUids = myDoc.data()?['blockedUids'] ?? [];
    final Set<String> blockedSet = blockedUids.map((e) => e.toString()).toSet();

    // Query online users (lastActiveAt within recent 2 minutes)
    final DateTime cutoff =
        DateTime.now().toUtc().subtract(const Duration(minutes: 2));
    final Timestamp cutoffTimestamp = Timestamp.fromDate(cutoff);

    final QuerySnapshot<Map<String, dynamic>> q = await db
        .collection('users')
        .where('lastActiveAt', isGreaterThan: cutoffTimestamp)
        .limit(100)
        .get();

    final List<dynamic> myInterestsRaw = myDoc.data()?['interests'] ?? [];
    final Set<String> myInterests = myInterestsRaw.map((e) => e.toString().toLowerCase()).toSet();

    final List<QueryDocumentSnapshot<Map<String, dynamic>>> eligible = [];

    for (final doc in q.docs) {
      final Map<String, dynamic> data = doc.data();
      final bool show = (data['showInDiscover'] as bool?) ?? true;
      final bool isReported = (data['isReported'] as bool?) ?? false;
      final List<dynamic> otherBlocked = data['blockedUids'] ?? [];

      if (show &&
          !isReported &&
          !allExcludes.contains(doc.id) &&
          !blockedSet.contains(doc.id) &&
          !otherBlocked.contains(currentUid)) {
        if (tagFilter != null && tagFilter.isNotEmpty && tagFilter != 'All') {
          final List<dynamic> tags = data['interests'] ?? [];
          final bool hasTag = tags.any(
            (t) => t.toString().toLowerCase() == tagFilter.toLowerCase(),
          );
          if (!hasTag) continue;
        }
        eligible.add(doc);
      }
    }

    if (eligible.isEmpty) return null;

    // Prioritize candidates with overlapping interest tags, then shuffle
    eligible.sort((a, b) {
      final List<dynamic> aTags = a.data()['interests'] ?? [];
      final List<dynamic> bTags = b.data()['interests'] ?? [];
      final int aMatches = aTags.where((t) => myInterests.contains(t.toString().toLowerCase())).length;
      final int bMatches = bTags.where((t) => myInterests.contains(t.toString().toLowerCase())).length;
      return bMatches.compareTo(aMatches);
    });

    // Shuffle top-tier matches slightly to preserve natural random discovery
    final int topCount = eligible.take(5).length;
    final topList = eligible.take(topCount).toList()..shuffle();

    return topList.first;
  }

  /// Returns a batch of random online candidates (up to [count]).
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> getCandidates({
    required String currentUid,
    required Set<String> excludeUids,
    int count = 5,
    String? tagFilter,
  }) async {
    final Set<String> allExcludes = await _getExcludes(currentUid, excludeUids);
    
    // Fetch blocker list for the current user
    final DocumentSnapshot<Map<String, dynamic>> myDoc =
        await db.collection('users').doc(currentUid).get();
    final List<dynamic> blockedUids = myDoc.data()?['blockedUids'] ?? [];
    final Set<String> blockedSet = blockedUids.map((e) => e.toString()).toSet();

    // Query online users (lastActiveAt within recent 2 minutes)
    final DateTime cutoff =
        DateTime.now().toUtc().subtract(const Duration(minutes: 2));
    final Timestamp cutoffTimestamp = Timestamp.fromDate(cutoff);

    final QuerySnapshot<Map<String, dynamic>> q = await db
        .collection('users')
        .where('lastActiveAt', isGreaterThan: cutoffTimestamp)
        .limit(100)
        .get();

    final List<QueryDocumentSnapshot<Map<String, dynamic>>> results = [];
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs = q.docs.toList();
    docs.shuffle();

    for (final doc in docs) {
      final Map<String, dynamic> data = doc.data();
      final bool show = (data['showInDiscover'] as bool?) ?? true;
      final bool isReported = (data['isReported'] as bool?) ?? false;
      final List<dynamic> otherBlocked = data['blockedUids'] ?? [];

      if (show &&
          !isReported &&
          !allExcludes.contains(doc.id) &&
          !blockedSet.contains(doc.id) &&
          !otherBlocked.contains(currentUid)) {
        if (tagFilter != null && tagFilter.isNotEmpty && tagFilter != 'All') {
          final List<dynamic> tags = data['interests'] ?? [];
          final bool hasTag = tags.any(
            (t) => t.toString().toLowerCase() == tagFilter.toLowerCase(),
          );
          if (!hasTag) continue;
        }
        results.add(doc);
        if (results.length >= count) break;
      }
    }

    return results;
  }
}

final Provider<MatchingRepo> matchingRepoProvider =
    Provider<MatchingRepo>((ref) {
  final FirebaseFirestore db = ref.read(firestoreProvider);
  return MatchingRepo(db: db);
});
